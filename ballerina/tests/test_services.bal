// Copyright (c) 2026 WSO2 LLC (http://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.

import ballerina/http;
import ballerina/lang.runtime;

// Mock of the Cohere v2 chat and embed APIs. It only records requests and returns canned
// responses; assertions are made in the test functions.
//
// The trigger is the first text (embed) or the text of the last user/tool message (chat):
//   STATUS_<code>[:<message>]   that status with {"id", "message"}
//   STATUS_<code>_TEXT          that status with a text/plain body
//   STATUS_<code>_EMPTY         that status with no body
//   STATUS_<code>_HTML          that status with an HTML body longer than 500 characters
//   STATUS_<code>_NO_MESSAGE    that status with {"id": "x"}
//   STATUS_<code>_OBJECT_MESSAGE that status with {"message": {"a": 1}}
//   MALFORMED_<variant>         a 200 response with a broken body
//   DECODE_<variant>            a valid raw JSON body testing number forms, block shapes and extra fields
//   SLOW                        waits 3 seconds, then answers normally
//   COUNT_MISMATCH              embed: one vector more than texts
//   WRONG_TYPE_KEY              embed: vectors only under a different type key than requested
//   FAIL_THEN_OK_<n>_<status>   the first n requests of the marker get <status>, then success
// Chat scripts:
//   TEXT:<reply>                a text reply
//   TOOL:<name>:<args>[|<name>:<args>...] tool calls with the raw argument strings
//   FINISH:<reason>[:<text>]    a text reply with that finish_reason
//   THINKING                    a thinking block followed by a text block
//   CITATIONS                   a text reply with citations, logprobs and unknown fields
// Anything else gets the text reply "echo: <text>".
// Markers ending in REJECT_EMPTY_SUFFIX get a 400 on embed when any text is empty.
// Embed returns one vector per text (see mockVector) of length output_dimension or 4, only under
// the requested embedding type key; the window is the marker's embed request count, from 0.

listener http:Listener mockListener = new (9090);

service /v2 on mockListener {
    resource function post chat(http:Request request) returns http:Response|error => handleChat(request);

    resource function post embed(http:Request request) returns http:Response|error => handleEmbed(request);
}

service /cohere/v2 on mockListener {
    resource function post chat(http:Request request) returns http:Response|error => handleChat(request);

    resource function post embed(http:Request request) returns http:Response|error => handleEmbed(request);
}

function capture(http:Request request) returns [string, json, int]|error {
    map<string> headers = {};
    foreach string name in request.getHeaderNames() {
        headers[name.toLowerAscii()] = check request.getHeader(name);
    }
    json body = check request.getJsonPayload();
    string authorization = headers["authorization"] ?: "";
    string marker = authorization.startsWith("Bearer ") ? authorization.substring(7) : NO_AUTH_MARKER;
    int count = captureRequest(marker, {path: request.rawPath, headers, body});
    return [marker, body, count];
}

function handleEmbed(http:Request request) returns http:Response|error {
    [string, json, int] [marker, body, _] = check capture(request);
    map<json> payload = check body.ensureType();
    string[] texts = check payload.get("texts").cloneWithType();
    string trigger = texts.length() > 0 ? texts[0] : "";
    http:Response? common = check commonTrigger(marker, trigger);
    if common is http:Response {
        return common;
    }
    if marker.endsWith(REJECT_EMPTY_SUFFIX) && texts.indexOf("") !is () {
        return statusResponse(400, "", EMPTY_TEXT_MESSAGE);
    }
    http:Response response = new;
    if trigger.startsWith("MALFORMED_") {
        response.setJsonPayload(malformedEmbed(trigger.substring(10)));
        if trigger == "MALFORMED_NON_JSON" {
            response.setTextPayload("<html>gateway</html>", "text/html");
        } else if trigger == "MALFORMED_EMPTY" {
            response.setTextPayload("", "application/json");
        }
        return response;
    }
    if trigger.startsWith("DECODE_") {
        response.setTextPayload(decodeEmbed(trigger.substring(7), texts.length()), "application/json");
        return response;
    }

    int window = getCapturedRequests(marker).filter(r => r.path.endsWith("/embed")).length() - 1;
    int dimension = payload.hasKey("output_dimension") ? check payload.get("output_dimension").ensureType() : MOCK_DIMENSION;
    string[] types = payload.hasKey("embedding_types") ? check payload.get("embedding_types").cloneWithType() : [];
    string embeddingType = types.length() > 0 ? types[0] : "float";
    if trigger == "WRONG_TYPE_KEY" {
        embeddingType = embeddingType == "float" ? "int8" : "float";
    }
    boolean ints = embeddingType == "int8" || embeddingType == "uint8";
    json[] vectors = [];
    int vectorCount = trigger == "COUNT_MISMATCH" ? texts.length() + 1 : texts.length();
    foreach int position in 0 ..< vectorCount {
        float[] vector = mockVector(window, position, dimension, embeddingType);
        vectors.push(ints ? vector.map(v => <int>v) : vector);
    }
    response.setJsonPayload({
        id: string `embed-${window}`,
        embeddings: {[embeddingType]: vectors},
        texts,
        meta: {api_version: {version: "2"}, billed_units: {input_tokens: texts.length()}},
        response_type: "embeddings_by_type"
    });
    return response;
}

function malformedEmbed(string variant) returns json {
    match variant {
        "NO_EMBEDDINGS" => {
            return {id: "x", texts: ["a"]};
        }
        "EMBEDDINGS_NOT_OBJECT" => {
            return {id: "x", embeddings: [[0.1, 0.2]]};
        }
        "TYPE_KEY_MISSING" => {
            return {id: "x", embeddings: {binary: [[1, 2]]}};
        }
        "FEWER_VECTORS" => {
            return {id: "x", embeddings: {'float: [], int8: [], uint8: []}};
        }
        "MORE_VECTORS" => {
            return {id: "x", embeddings: {'float: [[0.1], [0.2], [0.3]], int8: [[1], [2], [3]], uint8: [[1], [2], [3]]}};
        }
        "NON_NUMERIC" => {
            return {id: "x", embeddings: {'float: [[0.1, "x"]], int8: [[1, "x"]], uint8: [[1, "x"]]}};
        }
        "NULL_VECTOR" => {
            return {id: "x", embeddings: {'float: [()], int8: [()], uint8: [()]}};
        }
    }
    return {id: "x", embeddings: "unknown"};
}

// Raw float embed bodies; every vector is [1, 0.5, 1e-3, -2.5E+1] to keep the number forms in the wire text.
function decodeEmbed(string variant, int count) returns string {
    string vectors = string:'join(",", ...from int i in 0 ..< count
                select "[1, 0.5, 1e-3, -2.5E+1]");
    string embeddings = string `"embeddings": {"float": [${vectors}]}`;
    match variant {
        "EXTRA_FIELDS" => {
            return string `{"id": "x", ${embeddings}, "texts": ["a"], "response_type": "embeddings_by_type", `
                + string `"meta": {"api_version": {"version": "2", "is_experimental": false}, `
                + string `"billed_units": {"input_tokens": 3, "images": 0}, "warnings": ["w1"]}, `
                + string `"unknown_key": {"nested": [1, null, true]}}`;
        }
        "TOKENS_INT" => {
            return string `{"id": "x", ${embeddings}, "meta": {"billed_units": {"input_tokens": 12}}}`;
        }
        "TOKENS_DECIMAL" => {
            return string `{"id": "x", ${embeddings}, "meta": {"billed_units": {"input_tokens": 12.0}}}`;
        }
        "TOKENS_EXPONENT" => {
            return string `{"id": "x", ${embeddings}, "meta": {"billed_units": {"input_tokens": 1.2e1}}}`;
        }
    }
    return string `{"id": "x", ${embeddings}}`;
}

function handleChat(http:Request request) returns http:Response|error {
    [string, json, int] [marker, body, count] = check capture(request);
    map<json> payload = check body.ensureType();
    string trigger = lastUserOrToolText(check payload.get("messages").ensureType());
    http:Response? common = check commonTrigger(marker, trigger);
    if common is http:Response {
        return common;
    }
    http:Response response = new;
    if trigger.startsWith("MALFORMED_") {
        response.setJsonPayload(malformedChat(trigger.substring(10)));
        if trigger == "MALFORMED_NON_JSON" {
            response.setTextPayload("<html>gateway</html>", "text/html");
        } else if trigger == "MALFORMED_EMPTY" {
            response.setTextPayload("", "application/json");
        }
        return response;
    }
    if trigger.startsWith("DECODE_") {
        response.setTextPayload(decodeChat(trigger.substring(7)), "application/json");
        return response;
    }

    string id = string `chat-${count}`;
    string finishReason = "COMPLETE";
    map<json> message = {role: "assistant"};
    if trigger.startsWith("TEXT:") {
        message["content"] = [{'type: "text", text: trigger.substring(5)}];
    } else if trigger.startsWith("TOOL:") {
        json[] toolCalls = [];
        foreach string call in re `\|`.split(trigger.substring(5)) {
            string spec = call.startsWith("TOOL:") ? call.substring(5) : call;
            int? colon = spec.indexOf(":");
            string name = colon is int ? spec.substring(0, colon) : spec;
            string arguments = colon is int ? spec.substring(colon + 1) : "{}";
            toolCalls.push({
                id: string `call_${toolCalls.length()}_${name}`,
                'type: "function",
                'function: {name, arguments}
            });
        }
        finishReason = "TOOL_CALL";
        message["tool_plan"] = "I will call the requested tools.";
        message["tool_calls"] = toolCalls;
    } else if trigger.startsWith("FINISH:") {
        string rest = trigger.substring(7);
        int? colon = rest.indexOf(":");
        finishReason = colon is int ? rest.substring(0, colon) : rest;
        message["content"] = [{'type: "text", text: colon is int ? rest.substring(colon + 1) : "Stopped early."}];
    } else if trigger == "THINKING" {
        message["content"] = [
            {'type: "thinking", thinking: "Let me think about this."},
            {'type: "text", text: "The answer is 42."}
        ];
    } else if trigger == "CITATIONS" {
        message["content"] = [{'type: "text", text: "It is sunny in Colombo."}];
        message["citations"] = [
            {
                'start: 0,
                end: 8,
                text: "It is sunny",
                sources: [{'type: "tool", id: "call_0_getWeather:0", tool_output: {weather: "sunny"}}],
                content_index: 0,
                'type: "TEXT_CONTENT"
            }
        ];
        message["unknown_message_field"] = "ignored";
    } else {
        message["content"] = [{'type: "text", text: "echo: " + trigger}];
    }
    map<json> reply = {
        id,
        finish_reason: finishReason,
        message,
        usage: {billed_units: {input_tokens: 10, output_tokens: 5}, tokens: {input_tokens: 15, output_tokens: 5}}
    };
    if trigger == "CITATIONS" {
        reply["logprobs"] = [{token_ids: [1, 2], text: "It", logprobs: [-0.1]}];
        reply["unknown_field"] = {nested: true};
    }
    response.setJsonPayload(reply);
    return response;
}

// Raw chat bodies, so number forms and missing fields reach the decoder as sent.
function decodeChat(string variant) returns string {
    string text = string `{"type": "text", "text": "Final answer."}`;
    string usage = string `"usage": {"tokens": {"input_tokens": 12, "output_tokens": 3}}`;
    match variant {
        "TWO_TEXT" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [`
                + string `{"type": "text", "text": "Hello, "}, {"type": "text", "text": "world!"}]}, ${usage}}`;
        }
        "TEXT_AND_PLAN" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", `
                + string `"tool_plan": "I will answer directly.", "content": [${text}]}, ${usage}}`;
        }
        "UNKNOWN_BLOCK" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [`
                + string `{"type": "text", "text": "before "}, {"type": "image", "image_url": {"url": "u"}}, `
                + string `{"type": "text", "text": "after"}]}, ${usage}}`;
        }
        "NO_ID" => {
            return string `{"finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [${text}]}, ${usage}}`;
        }
        "NO_FINISH_REASON" => {
            return string `{"id": "x", "message": {"role": "assistant", "content": [${text}]}, ${usage}}`;
        }
        "USAGE_DECIMAL" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [${text}]}, `
                + string `"usage": {"billed_units": {"input_tokens": 12.0, "output_tokens": 3.0}, `
                + string `"tokens": {"input_tokens": 12.0, "output_tokens": 3.0}}}`;
        }
        "USAGE_EXPONENT" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [${text}]}, `
                + string `"usage": {"billed_units": {"input_tokens": 1.2e1, "output_tokens": 3E0}, `
                + string `"tokens": {"input_tokens": 1.2e1, "output_tokens": 3E0}}}`;
        }
        "THINKING_ONLY_MAX_TOKENS" => {
            return string `{"id": "x", "finish_reason": "MAX_TOKENS", "message": {"role": "assistant", "content": [`
                + string `{"type": "thinking", "thinking": "Still thinking..."}]}, ${usage}}`;
        }
        "EMPTY_CONTENT" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": []}}`;
        }
        "EMPTY_CONTENT_MAX_TOKENS" => {
            return string `{"id": "x", "finish_reason": "MAX_TOKENS", "message": {"role": "assistant", "content": []}}`;
        }
        "NO_CONTENT" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant"}}`;
        }
        "TOOL_NO_ARGUMENTS" => {
            return string `{"id": "x", "finish_reason": "TOOL_CALL", "message": {"role": "assistant", "tool_calls": [`
                + string `{"id": "c1", "type": "function", "function": {"name": "getTime"}}]}, ${usage}}`;
        }
        "TOOL_NO_ID" => {
            return string `{"id": "x", "finish_reason": "TOOL_CALL", "message": {"role": "assistant", "tool_calls": [`
                + string `{"type": "function", "function": {"name": "getTime", "arguments": "{\"zone\": \"UTC\"}"}}]}, `
                + usage + "}";
        }
        "TOOL_WITH_TEXT" => {
            return string `{"id": "x", "finish_reason": "TOOL_CALL", "message": {"role": "assistant", `
                + string `"tool_plan": "I will check the time.", "content": [{"type": "text", "text": "Checking now."}], `
                + string `"tool_calls": [{"id": "c1", "type": "function", "function": {"name": "getTime", `
                + string `"arguments": "{}"}}]}, ${usage}}`;
        }
        "TOOL_TRUNCATED_MAX_TOKENS" => {
            return string `{"id": "x", "finish_reason": "MAX_TOKENS", "message": {"role": "assistant", "tool_calls": [`
                + string `{"id": "c1", "type": "function", "function": {"name": "getResults", `
                + string `"arguments": "{\"name\": \"Al"}}]}, ${usage}}`;
        }
        "EMPTY_TEXT" => {
            return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [`
                + string `{"type": "text", "text": ""}], "tool_calls": []}}`;
        }
    }
    return string `{"id": "x", "finish_reason": "COMPLETE", "message": {"role": "assistant", "content": [${text}]}}`;
}

function lastUserOrToolText(json[] messages) returns string {
    foreach int i in 0 ..< messages.length() {
        json message = messages[messages.length() - 1 - i];
        if message !is map<json> {
            continue;
        }
        json role = message["role"];
        if role != "user" && role != "tool" {
            continue;
        }
        json content = message["content"];
        if content is string {
            return content;
        }
        if content is json[] {
            string[] texts = from json block in content
                where block is map<json> && block["text"] is string
                select <string>block["text"];
            return string:'join("", ...texts);
        }
        return "";
    }
    return "";
}

function malformedChat(string variant) returns json {
    match variant {
        "NO_MESSAGE" => {
            return {id: "x", finish_reason: "COMPLETE"};
        }
        "CONTENT_NOT_ARRAY" => {
            return {id: "x", finish_reason: "COMPLETE", message: {role: "assistant", content: {text: "hi"}}};
        }
        "BLOCK_NO_TYPE" => {
            return {id: "x", finish_reason: "COMPLETE", message: {role: "assistant", content: [{text: "hi"}]}};
        }
        "TOOL_CALLS_NOT_ARRAY" => {
            return {id: "x", finish_reason: "TOOL_CALL", message: {role: "assistant", tool_calls: {id: "c"}}};
        }
        "TOOL_CALL_NO_FUNCTION" => {
            return {id: "x", finish_reason: "TOOL_CALL", message: {role: "assistant", tool_calls: [{id: "c", 'type: "function"}]}};
        }
        "TOOL_CALL_NO_NAME" => {
            return {
                id: "x",
                finish_reason: "TOOL_CALL",
                message: {role: "assistant", tool_calls: [{id: "c", 'type: "function", 'function: {arguments: "{}"}}]}
            };
        }
    }
    return {id: "x", finish_reason: "COMPLETE", message: "unknown"};
}

// Handles the triggers shared by chat and embed; returns () when the request should be answered normally.
function commonTrigger(string marker, string trigger) returns http:Response|error? {
    if trigger == "SLOW" {
        runtime:sleep(3);
        return;
    }
    if trigger.startsWith("FAIL_THEN_OK_") {
        string[] parts = re `_`.split(trigger.substring(13));
        int failures = check int:fromString(parts[0]);
        int status = check int:fromString(parts[1]);
        if nextFailThenOkCount(marker, trigger) <= failures {
            return statusResponse(status, "", string `simulated ${status}`);
        }
        return;
    }
    if !trigger.startsWith("STATUS_") {
        return;
    }
    string spec = trigger.substring(7);
    string message = "";
    int? colon = spec.indexOf(":");
    if colon is int {
        message = spec.substring(colon + 1);
        spec = spec.substring(0, colon);
    }
    int status = check int:fromString(spec.substring(0, 3));
    string variant = spec.length() > 4 ? spec.substring(4) : "";
    return statusResponse(status, variant, colon is int ? message : string `simulated ${status}`);
}

function statusResponse(int status, string variant, string message) returns http:Response {
    http:Response response = new;
    response.statusCode = status;
    match variant {
        "TEXT" => {
            response.setTextPayload(string `plain text failure ${status}`, "text/plain");
        }
        "EMPTY" => {
        }
        "HTML" => {
            response.setTextPayload("<html><body>" + repeatText("x", 600) + "</body></html>", "text/html");
        }
        "NO_MESSAGE" => {
            response.setJsonPayload({id: "x"});
        }
        "OBJECT_MESSAGE" => {
            response.setJsonPayload({message: {a: 1}});
        }
        _ => {
            response.setJsonPayload({id: "x", message});
        }
    }
    return response;
}

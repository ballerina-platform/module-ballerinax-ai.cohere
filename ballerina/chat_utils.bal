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

import ballerina/ai;
import ballerina/ai.observe;

# Checks the chat init parameters that do not concern the connection.
#
# + modelType - The chat model name
# + maxTokens - The maximum output tokens
# + temperature - The sampling temperature
# + thinking - The reasoning settings
# + return - `()` when valid; otherwise, an `ai:Error`
isolated function validateChatParameters(string modelType, int maxTokens, decimal? temperature, Thinking? thinking)
        returns ai:Error? {
    if modelType.trim() == "" {
        return error ai:Error("'modelType' must not be empty.");
    }
    check validateMaxTokens(maxTokens);
    if temperature is decimal && temperature < 0d {
        return error ai:Error(string `'temperature' must be 0 or more, but was ${temperature}.`);
    }
    int? tokenBudget = thinking?.tokenBudget;
    if tokenBudget is int && tokenBudget < 1 {
        return error ai:Error(string `'thinking.tokenBudget' must be at least 1, but was ${tokenBudget}.`);
    }
}

# Maps ai chat messages to Cohere v2 messages, in the given order.
#
# + messages - The chat messages, or a single user message
# + return - The Cohere messages, or an `ai:Error` when there is nothing to send or a content is unsupported
isolated function toCohereMessages(ai:ChatMessage[]|ai:ChatUserMessage messages) returns map<json>[]|ai:Error {
    ai:ChatMessage[] chatMessages;
    if messages is ai:ChatUserMessage {
        chatMessages = [messages];
    } else {
        chatMessages = messages;
    }
    map<json>[] cohereMessages = [];
    // Synthesized tool-call ids: counters per tool name, and ids not yet answered by a tool result (D33).
    // Counters skip ids already given in the history so a synthesized id never repeats one (D66).
    map<int> idCounts = {};
    map<string[]> pendingIds = {};
    map<boolean> givenIds = givenToolCallIds(chatMessages);
    foreach ai:ChatMessage message in chatMessages {
        if message is ai:ChatUserMessage|ai:ChatSystemMessage {
            cohereMessages.push({role: message.role, content: check getChatMessageStringContent(message.content)});
        } else if message is ai:ChatAssistantMessage {
            map<json>? assistantMessage = toCohereAssistantMessage(message, idCounts, pendingIds, givenIds);
            if assistantMessage is map<json> {
                cohereMessages.push(assistantMessage);
            }
        } else {
            string? content = message.content;
            cohereMessages.push({
                role: "tool",
                tool_call_id: message.id ?: takePendingId(message.name, idCounts, pendingIds, givenIds),
                content: content is () || content == "" ? "null" : content
            });
        }
    }
    if cohereMessages.length() == 0 {
        return error ai:Error("At least one chat message with content is required.");
    }
    return cohereMessages;
}

isolated function toCohereAssistantMessage(ai:ChatAssistantMessage message, map<int> idCounts,
        map<string[]> pendingIds, map<boolean> givenIds) returns map<json>? {
    string? content = message.content;
    ai:FunctionCall[] toolCalls = message.toolCalls ?: [];
    if toolCalls.length() == 0 {
        return content is () || content == "" ? () : {role: ai:ASSISTANT, content};
    }
    json[] cohereToolCalls = [];
    foreach ai:FunctionCall toolCall in toolCalls {
        string? givenId = toolCall.id;
        string id = givenId ?: nextToolCallId(toolCall.name, idCounts, givenIds);
        if givenId is () {
            pendingIds[toolCall.name] = [...(pendingIds[toolCall.name] ?: []), id];
        }
        cohereToolCalls.push({
            id,
            'type: "function",
            'function: {name: toolCall.name, arguments: (toolCall.arguments ?: {}).toJsonString()}
        });
    }
    map<json> assistantMessage = {role: ai:ASSISTANT, tool_calls: cohereToolCalls};
    if content is string && content != "" {
        assistantMessage["tool_plan"] = content;
    }
    return assistantMessage;
}

# Returns the oldest synthesized id of an unanswered call to the tool, or a fresh id when there is none.
#
# + name - The tool name
# + idCounts - Per-name id counters, updated in place
# + pendingIds - Unanswered synthesized ids per tool name, updated in place
# + givenIds - Tool call ids already present in the history
# + return - The tool call id
isolated function takePendingId(string name, map<int> idCounts, map<string[]> pendingIds,
        map<boolean> givenIds) returns string {
    string[] pending = pendingIds[name] ?: [];
    if pending.length() == 0 {
        return nextToolCallId(name, idCounts, givenIds);
    }
    return pending.shift();
}

isolated function nextToolCallId(string name, map<int> idCounts, map<boolean> givenIds) returns string {
    int occurrence = (idCounts[name] ?: 0) + 1;
    string id = string `call_${name}_${occurrence}`;
    while givenIds.hasKey(id) {
        occurrence += 1;
        id = string `call_${name}_${occurrence}`;
    }
    idCounts[name] = occurrence;
    return id;
}

isolated function givenToolCallIds(ai:ChatMessage[] messages) returns map<boolean> {
    map<boolean> ids = {};
    foreach ai:ChatMessage message in messages {
        if message is ai:ChatAssistantMessage {
            foreach ai:FunctionCall toolCall in message.toolCalls ?: [] {
                string? id = toolCall.id;
                if id is string {
                    ids[id] = true;
                }
            }
        } else if message is ai:ChatFunctionMessage {
            string? id = message.id;
            if id is string {
                ids[id] = true;
            }
        }
    }
    return ids;
}

# Maps ai tool definitions to Cohere v2 function tools, in the given order.
#
# + tools - The tool definitions
# + return - The Cohere tools
isolated function toCohereTools(ai:ChatCompletionFunctions[] tools) returns json[] {
    return from ai:ChatCompletionFunctions tool in tools
        select {
            'type: "function",
            'function: {
                name: tool.name,
                description: tool.description,
                parameters: tool.parameters ?: {'type: "object", properties: {}}
            }
        };
}

# Flattens a prompt into text; only text documents and chunks are supported as document insertions.
#
# + prompt - The message content
# + return - The text, or an `ai:Error` for other documents
isolated function getChatMessageStringContent(ai:Prompt|string prompt) returns string|ai:Error {
    if prompt is string {
        return prompt;
    }
    string[] & readonly strings = prompt.strings;
    anydata[] insertions = prompt.insertions;
    string promptStr = strings[0];
    foreach int i in 0 ..< insertions.length() {
        string str = strings[i + 1];
        anydata insertion = insertions[i];
        if insertion is ai:TextDocument|ai:TextChunk {
            promptStr += insertion.content + " " + str;
            continue;
        }
        if insertion is ai:TextDocument[] {
            foreach ai:TextDocument doc in insertion {
                promptStr += doc.content + " ";
            }
            promptStr += str;
            continue;
        }
        if insertion is ai:TextChunk[] {
            foreach ai:TextChunk chunk in insertion {
                promptStr += chunk.content + " ";
            }
            promptStr += str;
            continue;
        }
        if insertion is ai:Document|ai:Document[] {
            return error ai:Error("Only Text Documents are currently supported.");
        }
        promptStr += insertion.toString() + str;
    }
    return promptStr.trim();
}

# Maps a Cohere v2 chat response to an assistant message.
#
# + payload - The response body
# + return - The assistant message, or an `ai:Error` for failed, empty or malformed responses
isolated function toAssistantMessage(json payload) returns ai:ChatAssistantMessage|ai:Error {
    map<json> message = check responseMessage(payload);
    json finishReason = payload is map<json> ? payload["finish_reason"] : ();
    string text = check responseText(message["content"]);
    ai:FunctionCall[] toolCalls = check responseToolCalls(message["tool_calls"]);
    string? content = text == "" ? () : text;
    json toolPlan = message["tool_plan"];
    if content is () && toolCalls.length() > 0 && toolPlan is string && toolPlan != "" {
        content = toolPlan;
    }
    if content is () && toolCalls.length() == 0 {
        if finishReason == MAX_TOKENS_FINISH_REASON {
            return error ai:LlmInvalidResponseError("The Cohere model stopped with finish reason 'MAX_TOKENS' "
                + "before producing an answer; increase 'maxTokens'.");
        }
        return error ai:LlmInvalidResponseError("Empty response from the model: no text content or tool calls.");
    }
    return {role: ai:ASSISTANT, content, toolCalls: toolCalls.length() == 0 ? () : toolCalls};
}

# Returns the message of a chat response, rejecting responses that ended with an error or a timeout.
#
# + payload - The response body
# + return - The `message` object, or an `ai:Error` for a missing message or a failed generation
isolated function responseMessage(json payload) returns map<json>|ai:Error {
    json message = payload is map<json> ? payload["message"] : ();
    if message !is map<json> {
        return error ai:LlmInvalidResponseError("The Cohere chat response has no 'message' object.");
    }
    json finishReason = payload is map<json> ? payload["finish_reason"] : ();
    if finishReason == ERROR_FINISH_REASON {
        return error ai:LlmInvalidResponseError("The Cohere model stopped with finish reason 'ERROR'.");
    }
    if finishReason == TIMEOUT_FINISH_REASON {
        return error ai:LlmConnectionError("The Cohere model stopped with finish reason 'TIMEOUT'.");
    }
    return message;
}

# Concatenates the text blocks of a response content; thinking and unknown blocks are skipped.
#
# + content - The `message.content` value
# + return - The text, or an `ai:LlmInvalidResponseError` when the content is malformed
isolated function responseText(json content) returns string|ai:LlmInvalidResponseError {
    if content is () {
        return "";
    }
    if content !is json[] {
        return error ai:LlmInvalidResponseError("The Cohere chat response 'message.content' is not an array.");
    }
    string text = "";
    foreach json block in content {
        json blockType = block is map<json> ? block["type"] : ();
        if blockType !is string {
            return error ai:LlmInvalidResponseError("The Cohere chat response has a content block without a type.");
        }
        if blockType != "text" {
            continue;
        }
        json blockText = block is map<json> ? block["text"] : ();
        if blockText !is string {
            return error ai:LlmInvalidResponseError("The Cohere chat response has a text block without text.");
        }
        text += blockText;
    }
    return text;
}

# Maps the tool calls of a response to function calls, in order.
#
# + toolCalls - The `message.tool_calls` value
# + return - The function calls, or an `ai:Error` when a tool call is malformed
isolated function responseToolCalls(json toolCalls) returns ai:FunctionCall[]|ai:Error {
    if toolCalls is () {
        return [];
    }
    if toolCalls !is json[] {
        return error ai:LlmInvalidResponseError("The Cohere chat response 'message.tool_calls' is not an array.");
    }
    ai:FunctionCall[] functionCalls = [];
    foreach json toolCall in toolCalls {
        json 'function = toolCall is map<json> ? toolCall["function"] : ();
        json name = 'function is map<json> ? 'function["name"] : ();
        if name !is string {
            return error ai:LlmInvalidResponseError("The Cohere chat response has a tool call without a function name.");
        }
        ai:FunctionCall functionCall = {name, arguments: check toolArguments(<map<json>>'function)};
        json id = toolCall is map<json> ? toolCall["id"] : ();
        if id is string {
            functionCall.id = id;
        }
        functionCalls.push(functionCall);
    }
    return functionCalls;
}

isolated function toolArguments(map<json> 'function) returns map<json>|ai:LlmError {
    json arguments = 'function["arguments"];
    if arguments is () || arguments == "" || arguments == "null" {
        return {};
    }
    json|error parsed = arguments is string ? arguments.fromJsonString() : arguments;
    if parsed is map<json> {
        return parsed;
    }
    return error ai:LlmError("Invalid or malformed arguments received in function call response.",
        parsed is error ? parsed : ());
}

# Maps thinking settings to the Cohere `thinking` object.
#
# + thinking - The thinking settings
# + return - The `thinking` request value
isolated function toCohereThinking(Thinking thinking) returns map<json> {
    map<json> cohereThinking = {'type: thinking.'type};
    int? tokenBudget = thinking?.tokenBudget;
    if tokenBudget is int {
        cohereThinking["token_budget"] = tokenBudget;
    }
    return cohereThinking;
}

# Records the response id, finish reason and token counts of a chat response on a span.
#
# + span - The chat or generate span
# + payload - The response body
isolated function addResponseDetails(observe:LlmSpan span, json payload) {
    if payload is map<json> {
        json id = payload["id"];
        if id is string {
            span.addResponseId(id);
        }
        json finishReason = payload["finish_reason"];
        if finishReason is string {
            span.addFinishReason(finishReason);
        }
    }
    int? inputTokens = usageTokens(payload, "input_tokens");
    if inputTokens is int {
        span.addInputTokenCount(inputTokens);
    }
    int? outputTokens = usageTokens(payload, "output_tokens");
    if outputTokens is int {
        span.addOutputTokenCount(outputTokens);
    }
}

# Reads a token count from a chat response's `usage.tokens`, falling back to `usage.billed_units`.
#
# + payload - The response body
# + key - `input_tokens` or `output_tokens`
# + return - The token count, or `()` when the response has none
isolated function usageTokens(json payload, string key) returns int? {
    json usage = payload is map<json> ? payload["usage"] : ();
    if usage !is map<json> {
        return ();
    }
    foreach string group in ["tokens", "billed_units"] {
        json units = usage[group];
        if units is map<json> {
            float? tokens = toFloat(units[key]);
            if tokens is float {
                return <int>tokens;
            }
        }
    }
    return ();
}

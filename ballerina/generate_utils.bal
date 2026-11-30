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
import ballerina/http;
import ballerina/lang.array;

// The `getResults` tool schema, and whether it wraps a non-object target in `{result}`.
type ResponseSchema record {|
    map<json> schema;
    boolean wrapped;
|};

// Called by the Java `Generator` shim with the provider's fields; the shim does not check the
// result type, so `ensureType` below does.
isolated function generateLlmResponse(http:Client httpClient, string serviceUrl, string modelType, int maxTokens,
        decimal? temperature, Thinking? thinking, SafetyMode? safetyMode, ai:Prompt prompt,
        typedesc<anydata> expectedResponseTypedesc) returns anydata|ai:Error {
    observe:GenerateContentSpan span = observe:createGenerateContentSpan(modelType);
    span.addProvider(PROVIDER_NAME);
    if temperature is decimal {
        span.addTemperature(temperature);
    }
    anydata|ai:Error result = generateResult(httpClient, serviceUrl, modelType, maxTokens, temperature, thinking,
            safetyMode, prompt, expectedResponseTypedesc, span);
    if result is anydata {
        anydata|error typed = result.ensureType(expectedResponseTypedesc);
        result = typed is error ? invalidGeneration(expectedResponseTypedesc, typed) : typed;
    }
    if result is ai:Error {
        span.close(result);
        return result;
    }
    span.addResponseModel(modelType);
    span.addOutputMessages(result.toJson());
    span.addOutputType(isPlainStringType(expectedResponseTypedesc) ? observe:TEXT : observe:JSON);
    span.close();
    return result;
}

isolated function generateResult(http:Client httpClient, string serviceUrl, string modelType, int maxTokens,
        decimal? temperature, Thinking? thinking, SafetyMode? safetyMode, ai:Prompt prompt,
        typedesc<anydata> td, observe:GenerateContentSpan span) returns anydata|ai:Error {
    ResponseSchema? responseSchema = isPlainStringType(td) ? () : check getResponseSchema(td);
    GenerateMode mode = generateMode(modelType);
    map<json>[] messages = [];
    if responseSchema is ResponseSchema && mode == AUTO_TOOL {
        messages.push({role: "system", content: GET_RESULTS_TOOL_INSTRUCTION});
    }
    messages.push({role: "user", content: check generateContent(prompt)});
    map<json> request = {
        model: modelType,
        messages,
        'stream: false,
        max_tokens: maxTokens
    };
    if temperature is decimal {
        request["temperature"] = temperature;
    }
    if responseSchema is ResponseSchema && mode != RESPONSE_FORMAT {
        json[] tools = [
            {
                'type: "function",
                'function: {
                    name: GET_RESULTS_TOOL,
                    description: GET_RESULTS_TOOL_DESCRIPTION,
                    parameters: responseSchema.schema
                }
            }
        ];
        request["tools"] = tools;
        if mode == FORCED_TOOL {
            request["tool_choice"] = "REQUIRED";
        }
        span.addTools(tools);
    } else {
        if responseSchema is ResponseSchema {
            request["response_format"] = {
                'type: "json_object",
                json_schema: toResponseFormatSchema(responseSchema.schema)
            };
        }
        // `safety_mode` cannot be combined with tools; these requests have none.
        if safetyMode is SafetyMode {
            request["safety_mode"] = safetyMode;
        }
    }
    if thinking is Thinking {
        request["thinking"] = toCohereThinking(thinking);
    }
    span.addInputMessages(messages);

    json payload = check postJson(httpClient, CHAT_PATH, request, serviceUrl);
    addResponseDetails(span, payload);
    map<json> message = check responseMessage(payload);
    json finishReason = payload is map<json> ? payload["finish_reason"] : ();
    if responseSchema is () {
        string text = check responseText(message["content"]);
        if text != "" {
            return text;
        }
        if finishReason == MAX_TOKENS_FINISH_REASON {
            return error ai:LlmInvalidResponseError("Empty response from the model: the Cohere model stopped with "
                + "finish reason 'MAX_TOKENS' before producing text; increase 'maxTokens'.");
        }
        return error ai:LlmInvalidResponseError("Empty response from the model: no text content.");
    }
    if mode == RESPONSE_FORMAT {
        return parseJsonText(check responseText(message["content"]), finishReason, responseSchema, td);
    }
    return parseResult(message["tool_calls"], finishReason, responseSchema, td);
}

// How `generate` asks a model for a typed value.
enum GenerateMode {
    // A `getResults` tool with `tool_choice: REQUIRED`
    FORCED_TOOL,
    // A `getResults` tool without `tool_choice`, plus a system instruction to call it
    AUTO_TOOL,
    // `response_format` with the JSON schema; no tools
    RESPONSE_FORMAT
}

// Chooses the method per model, from live checks against the Cohere API:
// - command-r and command-r-*: no `tool_choice`, and without it they skip the tool or leave fields empty;
//   `response_format` returns the requested JSON.
// - command-a-vision-*: no tool use at all; `response_format` works.
// - command-r7b-*: fills an empty nilable field with "no", "None" or "null" in tool calls (even with
//   `strict_tools`), so enums fail and strings get made-up values; `response_format` returns null.
// - command-a-plus-* and command-a-reasoning-*: reject `tool_choice` but reliably call the tool when instructed.
// - Every other model, including custom model IDs: forced tool, as in the other ballerinax/ai.* providers.
isolated function generateMode(string modelType) returns GenerateMode {
    string model = modelType.toLowerAscii();
    if model == "command-r" || model.startsWith("command-r-") || model.startsWith("command-r7b")
            || model.startsWith("command-a-vision") {
        return RESPONSE_FORMAT;
    }
    if model.startsWith("command-a-plus") || model.startsWith("command-a-reasoning") {
        return AUTO_TOOL;
    }
    return FORCED_TOOL;
}

// Rewrites a schema for `response_format`, which rejects `nullable` and fails on optional properties:
// every property becomes required, and nullable or optional ones accept `null`. Only schema keywords are
// rewritten; property names are data, so a field named `nullable`, `properties` or `required` is kept.
isolated function toResponseFormatSchema(json schema) returns json {
    if schema !is map<json> {
        return schema;
    }
    json properties = schema[PROPERTIES_KEY];
    map<json> converted = {};
    foreach [string, json] [key, value] in schema.entries() {
        if key == NULLABLE_KEY || (key == REQUIRED_KEY && properties is map<json>) {
            continue;
        }
        if key == PROPERTIES_KEY && value is map<json> {
            map<json> convertedProperties = {};
            foreach [string, json] [name, property] in value.entries() {
                json convertedProperty = toResponseFormatSchema(property);
                convertedProperties[name] = isRequiredProperty(schema, name)
                    ? convertedProperty : allowNull(convertedProperty);
            }
            converted[key] = convertedProperties;
            converted[REQUIRED_KEY] = convertedProperties.keys();
        } else if key == ITEMS_KEY {
            converted[key] = toResponseFormatSchema(value);
        } else if SCHEMA_LIST_KEYS.indexOf(key) is int && value is json[] {
            // `response_format` rejects `oneOf`; the members of a Ballerina union schema don't overlap, so `anyOf`
            // accepts the same values.
            string targetKey = key == ONE_OF_KEY && !schema.hasKey(ANY_OF_KEY) ? ANY_OF_KEY : key;
            converted[targetKey] = from json member in value
                select toResponseFormatSchema(member);
        } else {
            converted[key] = value;
        }
    }
    return schema[NULLABLE_KEY] == true ? allowNull(converted) : converted;
}

isolated function isRequiredProperty(map<json> schema, string name) returns boolean {
    json required = schema[REQUIRED_KEY];
    return required is json[] && required.indexOf(name) is int;
}

// Lets a schema accept `null`: adds "null" to `type` (and to `enum`, which would otherwise still reject it),
// or wraps the schema in `anyOf` with a null member when it has no type list to extend. Objects are always
// wrapped: `response_format` rejects a type list that contains "object".
isolated function allowNull(json schema) returns json {
    if schema is map<json> && !hasObjectType(schema) {
        json schemaType = schema[TYPE_KEY];
        json[]? types = ();
        if schemaType is string {
            types = [schemaType];
        } else if schemaType is json[] {
            types = schemaType;
        }
        if types is json[] {
            map<json> nullable = schema.clone();
            if types.indexOf(NULL_TYPE) is () {
                nullable[TYPE_KEY] = [...types, NULL_TYPE];
            }
            json values = schema[ENUM_KEY];
            if values is json[] && values.indexOf(()) is () {
                nullable[ENUM_KEY] = [...values, ()];
            }
            return nullable;
        }
    }
    return {anyOf: [schema, {'type: NULL_TYPE}]};
}

isolated function hasObjectType(map<json> schema) returns boolean {
    json schemaType = schema[TYPE_KEY];
    return schemaType == OBJECT_TYPE || (schemaType is json[] && schemaType.indexOf(OBJECT_TYPE) is int);
}

// Parses a `response_format` reply.
isolated function parseJsonText(string text, json finishReason, ResponseSchema responseSchema,
        typedesc<anydata> td) returns anydata|ai:Error {
    string hint = finishReason == MAX_TOKENS_FINISH_REASON
        ? " The response was cut off at 'maxTokens'; increase 'maxTokens'." : "";
    if text.trim() == "" {
        return error ai:LlmInvalidResponseError(string `Empty response from the model: no JSON content.${hint}`);
    }
    json|error parsed = text.fromJsonString();
    if parsed is error {
        return error ai:LlmInvalidGenerationError(string `The model's response is not valid JSON.${hint}`, parsed);
    }
    return toExpectedType(parsed, responseSchema, td, "The model's JSON response has");
}

// Reconciles `null` with the target type before the conversion, using the original (not rewritten) schema:
// - a `null` for an optional property that is not nilable is removed (`response_format` returns those as `null`,
//   see `toResponseFormatSchema`, and an optional Ballerina field cannot hold `()` unless it is also nilable);
// - a required nilable property the model left out is set to `null` (models often omit empty values).
isolated function normalizeNulls(json value, json schema) returns json {
    json objectSchema = memberFor(value, schema);
    if objectSchema !is map<json> {
        return value;
    }
    if value is map<json> {
        json properties = objectSchema[PROPERTIES_KEY];
        map<json> normalized = {};
        foreach [string, json] [name, item] in value.entries() {
            json propertySchema = properties is map<json> ? properties[name] : ();
            if item is () && propertySchema !is () && !isRequiredProperty(objectSchema, name)
                    && !isNullable(propertySchema) {
                continue;
            }
            normalized[name] = normalizeNulls(item, propertySchema);
        }
        json required = objectSchema[REQUIRED_KEY];
        if required is json[] && properties is map<json> {
            foreach json name in required {
                if name is string && !normalized.hasKey(name) && isNullable(properties[name]) {
                    normalized[name] = ();
                }
            }
        }
        return normalized;
    }
    if value is json[] {
        json items = objectSchema[ITEMS_KEY];
        return from json item in value
            select normalizeNulls(item, items);
    }
    return value;
}

// The schema to normalize a value against: for `anyOf`/`oneOf`, the first object member whose properties cover
// the value's keys (or the first array member for an array); otherwise the schema itself.
isolated function memberFor(json value, json schema) returns json {
    if schema !is map<json> || (schema.hasKey(PROPERTIES_KEY) || schema.hasKey(ITEMS_KEY)) {
        return schema;
    }
    foreach string key in [ANY_OF_KEY, ONE_OF_KEY] {
        json members = schema[key];
        if members !is json[] {
            continue;
        }
        foreach json member in members {
            if member !is map<json> {
                continue;
            }
            json properties = member[PROPERTIES_KEY];
            if value is map<json> && properties is map<json> && coversKeys(properties, value) {
                return member;
            }
            if value is json[] && member.hasKey(ITEMS_KEY) {
                return member;
            }
        }
    }
    return schema;
}

isolated function coversKeys(map<json> properties, map<json> value) returns boolean {
    foreach string name in value.keys() {
        if !properties.hasKey(name) {
            return false;
        }
    }
    return true;
}

isolated function isNullable(json schema) returns boolean {
    if schema !is map<json> {
        return false;
    }
    json schemaType = schema[TYPE_KEY];
    if schema[NULLABLE_KEY] == true || schemaType == NULL_TYPE || (schema.hasKey(TYPE_KEY) && schemaType is ())
            || (schemaType is json[] && schemaType.indexOf(NULL_TYPE) is int) {
        return true;
    }
    foreach string key in [ANY_OF_KEY, ONE_OF_KEY] {
        json members = schema[key];
        if members is json[] {
            foreach json member in members {
                if isNullable(member) {
                    return true;
                }
            }
        }
    }
    return false;
}

// `subject` starts the error message for a missing wrapper field, for example "The model's JSON response has".
isolated function toExpectedType(json parsed, ResponseSchema responseSchema, typedesc<anydata> td, string subject)
        returns anydata|ai:Error {
    json normalized = normalizeNulls(parsed, responseSchema.schema);
    json value = normalized;
    if responseSchema.wrapped {
        if normalized !is map<json> || !normalized.hasKey(RESULT_KEY) {
            return error ai:LlmInvalidGenerationError(string `${subject} no '${RESULT_KEY}' field.`);
        }
        value = normalized[RESULT_KEY];
    }
    anydata|error result = value.fromJsonWithType(td);
    return result is error ? invalidGeneration(td, result) : result;
}

isolated function getResponseSchema(typedesc<anydata> td) returns ResponseSchema|ai:Error {
    if td !is typedesc<json> {
        return error ai:LlmInvalidGenerationError(
            string `The expected type '${td.toString()}' must be a subtype of 'json'.`);
    }
    map<json> schema = check generateJsonSchemaForTypedescAsJson(td);
    if schema["type"] == "object" {
        return {schema, wrapped: false};
    }
    return {
        schema: {'type: "object", properties: {[RESULT_KEY]: schema}, required: [RESULT_KEY]},
        wrapped: true
    };
}

// Parses the `getResults` tool call (or the first tool call) as the expected type.
isolated function parseResult(json toolCalls, json finishReason, ResponseSchema responseSchema, typedesc<anydata> td)
        returns anydata|ai:Error {
    map<json>? resultFunction = ();
    if toolCalls is json[] {
        foreach json toolCall in toolCalls {
            json 'function = toolCall is map<json> ? toolCall["function"] : ();
            if 'function !is map<json> {
                continue;
            }
            if resultFunction is () || 'function["name"] == GET_RESULTS_TOOL {
                resultFunction = 'function;
            }
            if 'function["name"] == GET_RESULTS_TOOL {
                break;
            }
        }
    }
    if resultFunction is () {
        return error ai:LlmInvalidGenerationError(string `The model did not call the '${GET_RESULTS_TOOL}' tool, `
            + string `so no value of type '${td.toString()}' was returned.`);
    }
    json arguments = resultFunction["arguments"];
    json|error parsed = arguments is string ? arguments.fromJsonString() : arguments;
    if parsed is error {
        string hint = finishReason == MAX_TOKENS_FINISH_REASON
            ? " The response was cut off at 'maxTokens'; increase 'maxTokens'." : "";
        return error ai:LlmInvalidGenerationError(
            string `The '${GET_RESULTS_TOOL}' tool arguments are not valid JSON.${hint}`, parsed);
    }
    return toExpectedType(parsed, responseSchema, td, string `The '${GET_RESULTS_TOOL}' tool arguments have`);
}

isolated function invalidGeneration(typedesc<anydata> td, error cause) returns ai:LlmInvalidGenerationError =>
    error ai:LlmInvalidGenerationError(
        string `The model's response is not a valid '${td.toString()}': ${cause.message()}`, cause);

// Text insertions join the prompt text; adjacent text items of a document array are separated by newlines.
// Images become `image_url` parts in prompt order; with no images the content is one string.
isolated function generateContent(ai:Prompt prompt) returns json|ai:Error {
    string[] & readonly strings = prompt.strings;
    anydata[] insertions = prompt.insertions;
    json[] parts = [];
    string text = strings[0];
    foreach int i in 0 ..< insertions.length() {
        anydata insertion = insertions[i];
        if insertion is ai:Document|ai:Chunk {
            text = check addDocument(insertion, text, parts);
        } else if insertion is (ai:Document|ai:Chunk)[] {
            boolean previousIsText = false;
            foreach ai:Document|ai:Chunk document in insertion {
                boolean isText = document is ai:TextDocument|ai:TextChunk;
                if previousIsText && isText {
                    text += "\n";
                }
                text = check addDocument(document, text, parts);
                previousIsText = isText;
            }
        } else {
            text += insertion.toString();
        }
        text += strings[i + 1];
    }
    if parts.length() == 0 {
        return text;
    }
    if text != "" {
        parts.push({'type: "text", text});
    }
    return parts;
}

// Adds a document to the content and returns the pending text.
isolated function addDocument(ai:Document|ai:Chunk document, string text, json[] parts) returns string|ai:Error {
    if document is ai:TextDocument|ai:TextChunk {
        return text + document.content;
    }
    if document !is ai:ImageDocument {
        return error ai:Error("Only text and image documents are supported in generate prompts.");
    }
    if text != "" {
        parts.push({'type: "text", text});
    }
    parts.push({'type: "image_url", image_url: {url: check imageUrl(document)}});
    return "";
}

isolated function imageUrl(ai:ImageDocument document) returns string|ai:Error {
    ai:Url|byte[] content = document.content;
    if content is ai:Url {
        return content;
    }
    string? mimeType = document.metadata?.mimeType;
    if mimeType is () {
        return error ai:Error("Image documents with byte content need 'metadata.mimeType'.");
    }
    return string `data:${mimeType};base64,${array:toBase64(content)}`;
}

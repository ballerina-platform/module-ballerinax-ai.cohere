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
import ballerina/test;

type GenText string;

type GenAnswer "yes"|"no";

@test:Config
function testGenerateStringSendsTextRequest() returns error? {
    string marker = "test-api-key-generate-text";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string reply = check provider->generate(`TEXT:Hello there`);
    test:assertEquals(reply, "Hello there");
    test:assertEquals(check chatBody(marker), {
                                                  model: "command-a-03-2025",
                                                  messages: [{role: "user", content: "TEXT:Hello there"}],
                                                  'stream: false,
                                                  max_tokens: 4096
                                              });
}

@test:Config
function testGenerateStringAliasIsPlainString() returns error? {
    string marker = "test-api-key-generate-text-alias";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenText reply = check provider->generate(`TEXT:aliased`);
    test:assertEquals(reply, "aliased");
    map<json> body = check chatBody(marker);
    test:assertFalse(body.hasKey("tools"));
    test:assertFalse(body.hasKey("tool_choice"));
}

@test:Config
function testGenerateStringConcatenatesTextBlocks() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-text-blocks", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string twoBlocks = check provider->generate(`DECODE_TWO_TEXT`);
    test:assertEquals(twoBlocks, "Hello, world!");
    string skipsOtherBlocks = check provider->generate(`DECODE_UNKNOWN_BLOCK`);
    test:assertEquals(skipsOtherBlocks, "before after");
    string skipsThinking = check provider->generate(`THINKING`);
    test:assertEquals(skipsThinking, "The answer is 42.");
}

function stringEnumTargets() returns map<[typedesc<json>, string, json, anydata]> => {
    "enum": [GenColor, "\"red\"", {"type": "string"}, GEN_RED],
    "string literal union": [GenAnswer, "\"no\"", (), "no"]
};

@test:Config {dataProvider: stringEnumTargets}
function testGenerateStringEnumUsesToolPath(typedesc<json> td, string result, json resultSchema, anydata expected)
        returns error? {
    string marker = "test-api-key-generate-text-enum";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    anydata value = check provider->generate(`TOOL:getResults:{"result": ${result}}`, td);
    test:assertEquals(value, expected);
    map<json> body = check chatBody(marker);
    json[] tools = check body["tools"].ensureType();
    test:assertEquals(check tools[0].'function.name, "getResults");
    test:assertEquals(check tools[0].'function.parameters.required, ["result"]);
    if resultSchema !is () {
        test:assertEquals(check tools[0].'function.parameters.properties.result, resultSchema);
    }
    test:assertEquals(body["tool_choice"], "REQUIRED");
}

@test:Config
function testGenerateStringEnumWithStaticType() returns error? {
    string marker = "test-api-key-generate-text-enum-static";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenColor color = check provider->generate(`TOOL:getResults:{"result": "green"}`);
    test:assertEquals(color, GEN_GREEN);
    test:assertTrue((check chatBody(marker)).hasKey("tools"));
}

function emptyTextResponses() returns map<[string]> => {
    "empty text block": ["DECODE_EMPTY_TEXT"],
    "empty content": ["DECODE_EMPTY_CONTENT"],
    "no content": ["DECODE_NO_CONTENT"],
    "thinking only": ["DECODE_THINKING_ONLY_MAX_TOKENS"]
};

@test:Config {dataProvider: emptyTextResponses}
function testGenerateStringEmptyResponse(string trigger) returns error? {
    ModelProvider provider = check new ("test-api-key-generate-text-empty", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string|ai:Error reply = provider->generate(`${trigger}`);
    test:assertTrue(reply is ai:LlmInvalidResponseError);
    if reply is ai:Error {
        test:assertTrue(reply.message().startsWith("Empty response from the model"), reply.message());
    }
}

function maxTokensEmptyResponses() returns map<[string]> => {
    "thinking only": ["DECODE_THINKING_ONLY_MAX_TOKENS"],
    "empty content": ["DECODE_EMPTY_CONTENT_MAX_TOKENS"]
};

@test:Config {dataProvider: maxTokensEmptyResponses}
function testGenerateStringEmptyResponseAtMaxTokens(string trigger) returns error? {
    ModelProvider provider = check new ("test-api-key-generate-text-max-tokens", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string|ai:Error reply = provider->generate(`${trigger}`);
    if reply !is ai:LlmInvalidResponseError {
        test:assertFail(string `expected ai:LlmInvalidResponseError, got ${reply is string ? reply : reply.message()}`);
    }
    test:assertEquals(reply.message(), "Empty response from the model: the Cohere model stopped with finish reason "
            + "'MAX_TOKENS' before producing text; increase 'maxTokens'.");
}

function completeEmptyResponses() returns map<[string]> => {
    "empty text block": ["DECODE_EMPTY_TEXT"],
    "empty content": ["DECODE_EMPTY_CONTENT"],
    "no content": ["DECODE_NO_CONTENT"]
};

@test:Config {dataProvider: completeEmptyResponses}
function testGenerateStringEmptyResponseWithoutMaxTokens(string trigger) returns error? {
    ModelProvider provider = check new ("test-api-key-generate-text-complete-empty", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string|ai:Error reply = provider->generate(`${trigger}`);
    if reply !is ai:LlmInvalidResponseError {
        test:assertFail(string `expected ai:LlmInvalidResponseError, got ${reply is string ? reply : reply.message()}`);
    }
    test:assertEquals(reply.message(), "Empty response from the model: no text content.");
    test:assertFalse(reply.message().includes("MAX_TOKENS"));
}

@test:Config
function testGenerateStringTextAtMaxTokens() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-text-max-tokens-text", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string reply = check provider->generate(`FINISH:MAX_TOKENS:Partial answer`);
    test:assertEquals(reply, "Partial answer");
}

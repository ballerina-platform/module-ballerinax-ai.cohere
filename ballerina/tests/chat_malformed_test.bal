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

@test:Config {
    dataProvider: malformedChatCases
}
function testMalformedChatResponse(string trigger, string expectedMessage) returns error? {
    ModelProvider provider = check new ("test-api-key-chat-malformed-" + trigger, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([{role: ai:USER, content: trigger}]);
    if response !is ai:LlmInvalidResponseError {
        test:assertFail("expected an ai:LlmInvalidResponseError");
    }
    test:assertEquals(response.message(), expectedMessage);
}

function malformedChatCases() returns map<[string, string]> => {
    "non-JSON body": ["MALFORMED_NON_JSON", "The Cohere API returned a response that is not valid JSON"],
    "empty body": ["MALFORMED_EMPTY", "The Cohere API returned a response that is not valid JSON"],
    "missing message": ["MALFORMED_NO_MESSAGE", "The Cohere chat response has no 'message' object."],
    "message not an object": ["MALFORMED_UNKNOWN", "The Cohere chat response has no 'message' object."],
    "content not an array": ["MALFORMED_CONTENT_NOT_ARRAY", "The Cohere chat response 'message.content' is not an array."],
    "block without type": ["MALFORMED_BLOCK_NO_TYPE", "The Cohere chat response has a content block without a type."],
    "tool_calls not an array": [
        "MALFORMED_TOOL_CALLS_NOT_ARRAY",
        "The Cohere chat response 'message.tool_calls' is not an array."
    ],
    "tool call without function": [
        "MALFORMED_TOOL_CALL_NO_FUNCTION",
        "The Cohere chat response has a tool call without a function name."
    ],
    "tool call without function name": [
        "MALFORMED_TOOL_CALL_NO_NAME",
        "The Cohere chat response has a tool call without a function name."
    ]
};

@test:Config {
    dataProvider: emptyChatCases
}
function testEmptyChatResponse(string trigger) returns error? {
    ModelProvider provider = check new ("test-api-key-chat-empty-" + trigger, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([{role: ai:USER, content: trigger}]);
    if response !is ai:LlmInvalidResponseError {
        test:assertFail("expected an ai:LlmInvalidResponseError");
    }
    test:assertTrue(response.message().startsWith("Empty response from the model"), response.message());
}

function emptyChatCases() returns map<[string]> => {
    "empty content array": ["DECODE_EMPTY_CONTENT"],
    "no content": ["DECODE_NO_CONTENT"],
    "empty text and no tool calls": ["DECODE_EMPTY_TEXT"]
};

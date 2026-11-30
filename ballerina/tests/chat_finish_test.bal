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
    dataProvider: textFinishReasons
}
function testFinishReasonWithTextReturnsText(string reason, string text) returns error? {
    ModelProvider provider = check new ("test-api-key-chat-finish-" + reason, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage response = check provider->chat([{role: ai:USER, content: string `FINISH:${reason}:${text}`}]);
    test:assertEquals(response, <ai:ChatAssistantMessage>{role: ai:ASSISTANT, content: text, toolCalls: ()});
}

function textFinishReasons() returns map<[string, string]> => {
    "COMPLETE": ["COMPLETE", "All done."],
    "STOP_SEQUENCE": ["STOP_SEQUENCE", "Stopped at the sequence."],
    "MAX_TOKENS": ["MAX_TOKENS", "Cut off mid"],
    "unknown reason": ["NEW_REASON", "A newer finish reason."]
};

@test:Config
function testToolCallFinishReasonReturnsToolCalls() returns error? {
    ModelProvider provider = check new ("test-api-key-chat-finish-tool", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage response = check provider->chat([
        {role: ai:USER, content: string `TOOL:getWeather:{"city": "Colombo"}`}
    ]);
    test:assertEquals(response, <ai:ChatAssistantMessage>{
                role: ai:ASSISTANT,
                content: "I will call the requested tools.",
                toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}, id: "call_0_getWeather"}]
            });
}

@test:Config
function testErrorFinishReason() returns error? {
    ModelProvider provider = check new ("test-api-key-chat-finish-error", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([{role: ai:USER, content: "FINISH:ERROR:partial"}]);
    if response !is ai:LlmInvalidResponseError {
        test:assertFail("expected an ai:LlmInvalidResponseError");
    }
    test:assertEquals(response.message(), "The Cohere model stopped with finish reason 'ERROR'.");
}

@test:Config
function testTimeoutFinishReason() returns error? {
    ModelProvider provider = check new ("test-api-key-chat-finish-timeout", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([{role: ai:USER, content: "FINISH:TIMEOUT:partial"}]);
    if response !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError");
    }
    test:assertEquals(response.message(), "The Cohere model stopped with finish reason 'TIMEOUT'.");
}

@test:Config
function testMaxTokensWithOnlyThinking() returns error? {
    ModelProvider provider = check new ("test-api-key-chat-finish-thinking", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([
        {role: ai:USER, content: "DECODE_THINKING_ONLY_MAX_TOKENS"}
    ]);
    if response !is ai:LlmInvalidResponseError {
        test:assertFail("expected an ai:LlmInvalidResponseError");
    }
    test:assertTrue(response.message().includes("MAX_TOKENS"), response.message());
    test:assertTrue(response.message().includes("maxTokens"), response.message());
}

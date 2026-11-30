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

final readonly & string[] OPTIONAL_CHAT_KEYS = [
    "temperature",
    "stop_sequences",
    "tools",
    "strict_tools",
    "safety_mode",
    "thinking",
    "tool_choice",
    "response_format"
];

@test:Config
function testSingleTurnChatRequestBody() returns error? {
    string marker = "test-api-key-chat-single-turn";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    map<json> body = check chatBody(marker);
    test:assertEquals(body, {
                                model: "command-a-03-2025",
                                messages: [{role: "user", content: "hi"}],
                                'stream: false,
                                max_tokens: 4096
                            });
    foreach string key in OPTIONAL_CHAT_KEYS {
        test:assertFalse(body.hasKey(key), key);
    }
}

@test:Config
function testStreamIsFalseInEveryChatRequest() returns error? {
    string marker = "test-api-key-chat-stream";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, temperature = 0.5,
        safetyMode = STRICT, thinking = {'type: ENABLED, tokenBudget: 10}, strictTools = true
    );
    ai:ChatCompletionFunctions[] tools = [{name: "getWeather", description: "Gets the weather"}];
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    _ = check provider->chat({role: ai:USER, content: "hi"}, stop = "END");
    _ = check provider->chat([{role: ai:USER, content: "TOOL:getWeather:{}"}], tools);
    _ = check provider->chat([
        {role: ai:SYSTEM, content: "Be brief."},
        {role: ai:USER, content: "first"},
        {role: ai:ASSISTANT, content: "reply"},
        {role: ai:USER, content: "second"}
    ], tools, "STOP");
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 4);
    foreach CapturedRequest request in captured {
        map<json> body = check request.body.ensureType();
        test:assertEquals(body["stream"], false);
    }
}

@test:Config
function testTextReplyMapsToAssistantMessage() returns error? {
    string marker = "test-api-key-chat-text-reply";
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage response = check provider->chat([{role: ai:USER, content: "TEXT:Hello there!"}]);
    test:assertEquals(response, <ai:ChatAssistantMessage>{role: ai:ASSISTANT, content: "Hello there!", toolCalls: ()});
    test:assertEquals(response.role, ai:ASSISTANT);
    test:assertEquals(response.content, "Hello there!");
    test:assertEquals(response.toolCalls, ());
}

@test:Config
function testSingleUserMessageSendsSameBodyAsArray() returns error? {
    string marker = "test-api-key-chat-single-message";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatUserMessage message = {role: ai:USER, content: "hello"};
    ai:ChatAssistantMessage single = check provider->chat(message);
    ai:ChatAssistantMessage array = check provider->chat([message]);
    test:assertEquals(single, array);
    test:assertEquals(check chatBody(marker, 0), check chatBody(marker, 1));
}

@test:Config
function testEmptyChatReturnsErrorWithoutRequest() returns error? {
    string marker = "test-api-key-chat-empty";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([]);
    if response !is ai:Error {
        test:assertFail("expected an ai:Error for an empty message list");
    }
    test:assertEquals(response.message(), "At least one chat message with content is required.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

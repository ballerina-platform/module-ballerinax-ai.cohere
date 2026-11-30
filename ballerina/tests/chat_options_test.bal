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

final SafetyMode[] & readonly safetyModes = [CONTEXTUAL, STRICT, OFF];

final ai:ChatCompletionFunctions[] & readonly weatherTools = [
    {name: "getWeather", description: "Gets the weather"}
];

final ai:ChatCompletionFunctions[] & readonly weatherAndTimeTools = [
    {name: "getWeather", description: "Gets the weather"},
    {
        name: "getTime",
        description: "Gets the time",
        parameters: {'type: "object", properties: {city: {'type: "string"}}}
    }
];

@test:Config
function testChatStopUnset() returns error? {
    string marker = "test-api-key-chat-stop-unset";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    test:assertFalse((check chatBody(marker)).hasKey("stop_sequences"));
}

@test:Config
function testChatStopSequence() returns error? {
    string marker = "test-api-key-chat-stop-end";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], stop = "END");
    test:assertEquals((check chatBody(marker))["stop_sequences"], ["END"]);
}

@test:Config
function testChatEmptyStopSequence() returns error? {
    string marker = "test-api-key-chat-stop-empty";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], stop = "");
    test:assertFalse((check chatBody(marker)).hasKey("stop_sequences"));
}

@test:Config
function testChatStopSequenceFinishReason() returns error? {
    string marker = "test-api-key-chat-stop-finish";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage reply = check provider->chat([
        {role: ai:USER, content: "FINISH:STOP_SEQUENCE:Counting one two three"}
    ], stop = "END");
    test:assertEquals(reply.content, "Counting one two three");
    test:assertEquals((check chatBody(marker))["stop_sequences"], ["END"]);
}

@test:Config
function testChatSafetyModeUnset() returns error? {
    string marker = "test-api-key-chat-safety-unset";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], weatherTools);
    test:assertFalse((check chatBody(marker)).hasKey("safety_mode"));
    test:assertFalse((check chatBody(marker, 1)).hasKey("safety_mode"));
}

@test:Config {
    dataProvider: safetyModesByModel
}
function testChatSafetyModeWithoutTools(SafetyMode safetyMode, string model) returns error? {
    string marker = string `test-api-key-chat-safety-${safetyMode}-${model}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, model, serviceUrl = MOCK_SERVICE_URL, safetyMode = safetyMode);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["safety_mode"], safetyMode);
    test:assertEquals(body["model"], model);
}

function safetyModesByModel() returns map<[SafetyMode, string]> {
    map<[SafetyMode, string]> cases = {};
    foreach SafetyMode safetyMode in safetyModes {
        foreach string model in [COMMAND_A_03_2025, COMMAND_R7B_12_2024, COMMAND_R_08_2024, "my-custom-model"] {
            cases[string `${safetyMode} ${model}`] = [safetyMode, model];
        }
    }
    return cases;
}

@test:Config {
    dataProvider: safetyModesWithTools
}
function testChatSafetyModeOmittedWithTools(SafetyMode safetyMode, int toolCount) returns error? {
    string marker = string `test-api-key-chat-safety-tools-${safetyMode}-${toolCount}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, safetyMode = safetyMode);
    ai:ChatCompletionFunctions[] tools = toolCount == 1 ? weatherTools : weatherAndTimeTools;
    _ = check provider->chat([{role: ai:USER, content: "hi"}], tools);
    map<json> body = check chatBody(marker);
    test:assertFalse(body.hasKey("safety_mode"));
    json[] sentTools = check body["tools"].ensureType();
    test:assertEquals(sentTools.length(), toolCount);
}

function safetyModesWithTools() returns map<[SafetyMode, int]> {
    map<[SafetyMode, int]> cases = {};
    foreach SafetyMode safetyMode in safetyModes {
        foreach int toolCount in [1, 2] {
            cases[string `${safetyMode} ${toolCount}`] = [safetyMode, toolCount];
        }
    }
    return cases;
}

@test:Config
function testChatThinkingUnset() returns error? {
    string marker = "test-api-key-chat-thinking-unset";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    test:assertFalse((check chatBody(marker)).hasKey("thinking"));
}

@test:Config {
    dataProvider: thinkingSettings
}
function testChatThinking(Thinking thinking, json expected) returns error? {
    string marker = string `test-api-key-chat-thinking-${thinking.'type}-${thinking?.tokenBudget ?: 0}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, thinking = thinking);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    test:assertEquals((check chatBody(marker))["thinking"], expected);
}

function thinkingSettings() returns map<[Thinking, json]> => {
    "enabled": [{'type: ENABLED}, {"type": "enabled"}],
    "enabled budget 1024": [{'type: ENABLED, tokenBudget: 1024}, {"type": "enabled", "token_budget": 1024}],
    "enabled budget 1": [{'type: ENABLED, tokenBudget: 1}, {"type": "enabled", "token_budget": 1}],
    "disabled": [{'type: DISABLED}, {"type": "disabled"}],
    "disabled budget 100": [{'type: DISABLED, tokenBudget: 100}, {"type": "disabled", "token_budget": 100}]
};

@test:Config {
    dataProvider: invalidThinkingBudgets
}
function testInvalidChatThinkingBudget(int tokenBudget) {
    string marker = string `test-api-key-chat-thinking-invalid-${tokenBudget}`;
    clearCapturedRequests(marker);
    ModelProvider|ai:Error provider = new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL,
        thinking = {'type: ENABLED, tokenBudget}
    );
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for tokenBudget ${tokenBudget}`);
    }
    test:assertEquals(provider.message(),
            string `'thinking.tokenBudget' must be at least 1, but was ${tokenBudget}.`);
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function invalidThinkingBudgets() returns map<[int]> => {
    "0": [0],
    "-5": [-5]
};

@test:Config
function testChatThinkingContentNotReturned() returns error? {
    string marker = "test-api-key-chat-thinking-content";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL,
        thinking = {'type: ENABLED, tokenBudget: 1024}
    );
    ai:ChatAssistantMessage reply = check provider->chat([{role: ai:USER, content: "THINKING"}]);
    test:assertEquals(reply.content, "The answer is 42.");
    test:assertFalse((reply.content ?: "").includes("Let me think"));
    test:assertEquals(reply.toolCalls, ());
}

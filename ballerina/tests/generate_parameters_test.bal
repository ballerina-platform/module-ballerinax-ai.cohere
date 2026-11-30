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

import ballerina/test;

// Sends one chat, one tool-path generate and one string-target generate; returns the three bodies.
function chatAndGenerateBodies(string marker, ModelProvider provider) returns [map<json>, map<json>, map<json>]|error {
    clearCapturedRequests(marker);
    _ = check provider->chat({role: "user", content: "TEXT:hi"});
    GenPerson _ = check provider->generate(`${GEN_PERSON_ARGUMENTS}`);
    string _ = check provider->generate(`TEXT:hi`);
    return [check chatBody(marker, 0), check chatBody(marker, 1), check chatBody(marker, 2)];
}

function generateParameterSettings() returns map<[int, decimal?, Thinking?]> => {
    "defaults": [4096, (), ()],
    "max tokens only": [1, (), ()],
    "temperature zero": [4000, 0.0, ()],
    "temperature and thinking enabled": [8000, 0.3, {'type: ENABLED}],
    "thinking with budget": [64000, 1.0, {'type: ENABLED, tokenBudget: 1024}],
    "thinking disabled": [2000, 1.5, {'type: DISABLED}]
};

@test:Config {dataProvider: generateParameterSettings}
function testGenerateSendsChatParameters(int maxTokens, decimal? temperature, Thinking? thinking) returns error? {
    string marker = string `test-api-key-generate-params-${maxTokens}`;
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, maxTokens = maxTokens,
        temperature = temperature, thinking = thinking
    );
    [map<json>, map<json>, map<json>] [chat, toolPath, stringPath] = check chatAndGenerateBodies(marker, provider);
    foreach string key in ["max_tokens", "temperature", "thinking"] {
        test:assertEquals(toolPath.hasKey(key), chat.hasKey(key), key);
        test:assertEquals(toolPath[key], chat[key], key);
        test:assertEquals(stringPath.hasKey(key), chat.hasKey(key), key);
        test:assertEquals(stringPath[key], chat[key], key);
    }
    test:assertEquals(toolPath["max_tokens"], maxTokens);
    test:assertEquals(toolPath.hasKey("temperature"), temperature is decimal);
    test:assertEquals(toolPath.hasKey("thinking"), thinking is Thinking);
}

function generateSafetyModes() returns map<[SafetyMode]> => {
    "contextual": [CONTEXTUAL],
    "strict": [STRICT],
    "off": [OFF]
};

@test:Config {dataProvider: generateSafetyModes}
function testGenerateSafetyModeOnlyOnStringPath(SafetyMode safetyMode) returns error? {
    string marker = string `test-api-key-generate-safety-${safetyMode}`;
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, safetyMode = safetyMode);
    [map<json>, map<json>, map<json>] [chat, toolPath, stringPath] = check chatAndGenerateBodies(marker, provider);
    test:assertEquals(chat["safety_mode"], safetyMode);
    test:assertFalse(toolPath.hasKey("safety_mode"));
    test:assertEquals(stringPath["safety_mode"], safetyMode);
}

@test:Config
function testGenerateSafetyModeUnset() returns error? {
    string marker = "test-api-key-generate-safety-unset";
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    [map<json>, map<json>, map<json>] [_, toolPath, stringPath] = check chatAndGenerateBodies(marker, provider);
    test:assertFalse(toolPath.hasKey("safety_mode"));
    test:assertFalse(stringPath.hasKey("safety_mode"));
}

function generateStrictToolsSettings() returns map<[boolean?]> => {
    "unset": [()],
    "true": [true],
    "false": [false]
};

@test:Config {dataProvider: generateStrictToolsSettings}
function testGenerateNeverSendsStrictTools(boolean? strictTools) returns error? {
    string marker = string `test-api-key-generate-strict-${strictTools.toString()}`;
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, strictTools = strictTools);
    [map<json>, map<json>, map<json>] [_, toolPath, stringPath] = check chatAndGenerateBodies(marker, provider);
    test:assertTrue(toolPath.hasKey("tools"));
    test:assertFalse(toolPath.hasKey("strict_tools"));
    test:assertFalse(stringPath.hasKey("strict_tools"));
}

@test:Config
function testGenerateNeverSendsStopSequences() returns error? {
    string marker = "test-api-key-generate-stop";
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, temperature = 0.2,
        safetyMode = STRICT, thinking = {'type: ENABLED, tokenBudget: 100}, strictTools = true
    );
    [map<json>, map<json>, map<json>] [_, toolPath, stringPath] = check chatAndGenerateBodies(marker, provider);
    test:assertFalse(toolPath.hasKey("stop_sequences"));
    test:assertFalse(stringPath.hasKey("stop_sequences"));
    test:assertEquals(toolPath, {
                                    model: "command-a-03-2025",
                                    messages: [{role: "user", content: GEN_PERSON_ARGUMENTS}],
                                    'stream: false,
                                    max_tokens: 4096,
                                    temperature: 0.2d,
                                    tools: GEN_PERSON_TOOLS,
                                    tool_choice: "REQUIRED",
                                    thinking: {'type: "enabled", token_budget: 100}
                                });
    test:assertEquals(stringPath, {
                                      model: "command-a-03-2025",
                                      messages: [{role: "user", content: "TEXT:hi"}],
                                      'stream: false,
                                      max_tokens: 4096,
                                      temperature: 0.2d,
                                      safety_mode: "STRICT",
                                      thinking: {'type: "enabled", token_budget: 100}
                                  });
}

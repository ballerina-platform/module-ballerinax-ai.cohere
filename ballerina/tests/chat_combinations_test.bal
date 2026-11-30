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

const CUSTOM_CHAT_MODEL = "my-private-command-model";

final json[] & readonly weatherToolsBody = [
    {
        'type: "function",
        'function: {
            name: "getWeather",
            description: "Gets the weather",
            parameters: {'type: "object", properties: {}}
        }
    }
];

@test:Config {dataProvider: chatOptionMatrix}
function testChatOptionMatrix(SafetyMode? safetyMode, ThinkingType? thinkingType, boolean? strictTools,
        boolean withTool) returns error? {
    string marker = string `test-api-key-matrix-${safetyMode ?: "unset"}-${thinkingType ?: "unset"}-${
        optionLabel(strictTools)}-${withTool}`;
    clearCapturedRequests(marker);
    Thinking? thinking = thinkingType is ThinkingType ? {'type: thinkingType} : ();
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, safetyMode = safetyMode,
        thinking = thinking, strictTools = strictTools
    );
    _ = check provider->chat([{role: ai:USER, content: "hi"}], withTool ? weatherTools : []);

    map<json> expected = {
        model: COMMAND_A_03_2025,
        messages: [{role: "user", content: "hi"}],
        'stream: false,
        max_tokens: 4096
    };
    if withTool {
        expected["tools"] = weatherToolsBody;
        if strictTools is boolean {
            expected["strict_tools"] = strictTools;
        }
    } else if safetyMode is SafetyMode {
        expected["safety_mode"] = safetyMode;
    }
    if thinkingType is ThinkingType {
        expected["thinking"] = {'type: thinkingType};
    }
    map<json> body = check chatBody(marker);
    test:assertEquals(body.hasKey("safety_mode"), safetyMode is SafetyMode && !withTool);
    test:assertEquals(body.hasKey("thinking"), thinkingType is ThinkingType);
    test:assertEquals(body.hasKey("strict_tools"), strictTools is boolean && withTool);
    test:assertEquals(body.hasKey("tools"), withTool);
    test:assertEquals(body, expected);
}

function chatOptionMatrix() returns map<[SafetyMode?, ThinkingType?, boolean?, boolean]> {
    (SafetyMode?)[] safetyModeOptions = [(), CONTEXTUAL, STRICT, OFF];
    (ThinkingType?)[] thinkingTypeOptions = [(), ENABLED, DISABLED];
    (boolean?)[] strictToolsOptions = [(), true, false];
    map<[SafetyMode?, ThinkingType?, boolean?, boolean]> cases = {};
    foreach SafetyMode? safetyMode in safetyModeOptions {
        foreach ThinkingType? thinkingType in thinkingTypeOptions {
            foreach boolean? strictTools in strictToolsOptions {
                foreach boolean withTool in [false, true] {
                    string name = string `safetyMode=${safetyMode ?: "unset"} thinking=${thinkingType ?: "unset"
                        } strictTools=${optionLabel(strictTools)} tools=${withTool ? "one" : "none"}`;
                    cases[name] = [safetyMode, thinkingType, strictTools, withTool];
                }
            }
        }
    }
    return cases;
}

@test:Config
function testChatOptionMatrixSize() {
    test:assertEquals(chatOptionMatrix().length(), 72);
}

function optionLabel(boolean? value) returns string => value is () ? "unset" : value.toString();

type PairwiseChatCase record {|
    string modelType;
    int maxTokens;
    decimal? temperature;
    string? stop;
    int? tokenBudget;
|};

final PairwiseChatCase[] & readonly pairwiseChatCases = [
    {modelType: COMMAND_A_PLUS_05_2026, maxTokens: 4096, temperature: (), stop: "END", tokenBudget: 1024},
    {modelType: COMMAND_A_PLUS_05_2026, maxTokens: 1, temperature: 0.0, stop: (), tokenBudget: ()},
    {modelType: COMMAND_A_PLUS_05_2026, maxTokens: 1, temperature: 1.0, stop: (), tokenBudget: 1024},
    {modelType: COMMAND_A_03_2025, maxTokens: 1, temperature: (), stop: "END", tokenBudget: ()},
    {modelType: COMMAND_A_03_2025, maxTokens: 1, temperature: 0.0, stop: "END", tokenBudget: 1024},
    {modelType: COMMAND_A_03_2025, maxTokens: 4096, temperature: 1.0, stop: (), tokenBudget: 1024},
    {modelType: COMMAND_A_REASONING_08_2025, maxTokens: 1, temperature: (), stop: "END", tokenBudget: 1024},
    {modelType: COMMAND_A_REASONING_08_2025, maxTokens: 4096, temperature: 0.0, stop: "END", tokenBudget: ()},
    {modelType: COMMAND_A_REASONING_08_2025, maxTokens: 1, temperature: 1.0, stop: (), tokenBudget: 1024},
    {modelType: COMMAND_A_VISION_07_2025, maxTokens: 4096, temperature: (), stop: "END", tokenBudget: ()},
    {modelType: COMMAND_A_VISION_07_2025, maxTokens: 4096, temperature: 0.0, stop: (), tokenBudget: ()},
    {modelType: COMMAND_A_VISION_07_2025, maxTokens: 1, temperature: 1.0, stop: (), tokenBudget: 1024},
    {modelType: COMMAND_A_TRANSLATE_08_2025, maxTokens: 4096, temperature: (), stop: "END", tokenBudget: 1024},
    {modelType: COMMAND_A_TRANSLATE_08_2025, maxTokens: 1, temperature: 0.0, stop: (), tokenBudget: 1024},
    {modelType: COMMAND_A_TRANSLATE_08_2025, maxTokens: 1, temperature: 1.0, stop: (), tokenBudget: ()},
    {modelType: COMMAND_R7B_12_2024, maxTokens: 4096, temperature: (), stop: (), tokenBudget: 1024},
    {modelType: COMMAND_R7B_12_2024, maxTokens: 1, temperature: 0.0, stop: (), tokenBudget: ()},
    {modelType: COMMAND_R7B_12_2024, maxTokens: 4096, temperature: 1.0, stop: "END", tokenBudget: 1024},
    {modelType: COMMAND_R_PLUS_08_2024, maxTokens: 1, temperature: (), stop: "END", tokenBudget: 1024},
    {modelType: COMMAND_R_PLUS_08_2024, maxTokens: 4096, temperature: 0.0, stop: "END", tokenBudget: ()},
    {modelType: COMMAND_R_PLUS_08_2024, maxTokens: 4096, temperature: 1.0, stop: (), tokenBudget: ()},
    {modelType: COMMAND_R_08_2024, maxTokens: 4096, temperature: (), stop: "END", tokenBudget: ()},
    {modelType: COMMAND_R_08_2024, maxTokens: 4096, temperature: 0.0, stop: "END", tokenBudget: ()},
    {modelType: COMMAND_R_08_2024, maxTokens: 1, temperature: 1.0, stop: (), tokenBudget: 1024},
    {modelType: CUSTOM_CHAT_MODEL, maxTokens: 4096, temperature: (), stop: (), tokenBudget: 1024},
    {modelType: CUSTOM_CHAT_MODEL, maxTokens: 1, temperature: 0.0, stop: (), tokenBudget: ()},
    {modelType: CUSTOM_CHAT_MODEL, maxTokens: 4096, temperature: 1.0, stop: "END", tokenBudget: 1024}
];

@test:Config {dataProvider: pairwiseChatCaseData}
function testPairwiseChatParameters(int index) returns error? {
    PairwiseChatCase case = pairwiseChatCases[index];
    string marker = string `test-api-key-pairwise-${index}`;
    clearCapturedRequests(marker);
    int? tokenBudget = case.tokenBudget;
    Thinking? thinking = tokenBudget is int ? {'type: ENABLED, tokenBudget} : ();
    ModelProvider provider = check new (marker, case.modelType, MOCK_SERVICE_URL, case.maxTokens, case.temperature,
        thinking = thinking
    );
    _ = check provider->chat([{role: ai:USER, content: "hi"}], stop = case.stop);

    map<json> expected = {
        model: case.modelType,
        messages: [{role: "user", content: "hi"}],
        'stream: false,
        max_tokens: case.maxTokens
    };
    decimal? temperature = case.temperature;
    if temperature is decimal {
        expected["temperature"] = temperature;
    }
    string? stop = case.stop;
    if stop is string {
        expected["stop_sequences"] = [stop];
    }
    if tokenBudget is int {
        expected["thinking"] = {'type: "enabled", token_budget: tokenBudget};
    }
    test:assertEquals(check chatBody(marker), expected);
}

function pairwiseChatCaseData() returns map<[int]> {
    map<[int]> cases = {};
    foreach int index in 0 ..< pairwiseChatCases.length() {
        PairwiseChatCase case = pairwiseChatCases[index];
        cases[string `${index} ${case.modelType}`] = [index];
    }
    return cases;
}

@test:Config
function testPairwiseChatCasesCoverEveryPair() {
    int[] domainSizes = [9, 2, 3, 2, 2];
    string[][] rows = from PairwiseChatCase case in pairwiseChatCases
        select [
            case.modelType,
            case.maxTokens.toString(),
            case.temperature.toString(),
            case.stop.toString(),
            case.tokenBudget.toString()
        ];
    foreach int i in 0 ..< domainSizes.length() {
        foreach int j in i + 1 ..< domainSizes.length() {
            map<()> pairs = {};
            foreach string[] row in rows {
                pairs[string `${row[i]}|${row[j]}`] = ();
            }
            test:assertEquals(pairs.length(), domainSizes[i] * domainSizes[j],
                    string `factors ${i} and ${j} miss a value pair`);
        }
    }
}

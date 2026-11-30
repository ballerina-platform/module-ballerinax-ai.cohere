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
    dataProvider: responseContentCases
}
function testChatResponseContent(string trigger, string expected) returns error? {
    string marker = string `test-api-key-chat-response-${trigger}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage response = check provider->chat([{role: ai:USER, content: trigger}]);
    test:assertEquals(response, <ai:ChatAssistantMessage>{role: ai:ASSISTANT, content: expected, toolCalls: ()});
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

function responseContentCases() returns map<[string, string]> => {
    "two text blocks": ["DECODE_TWO_TEXT", "Hello, world!"],
    "thinking block skipped": ["THINKING", "The answer is 42."],
    "tool_plan ignored without tool calls": ["DECODE_TEXT_AND_PLAN", "Final answer."],
    "citations and extras ignored": ["CITATIONS", "It is sunny in Colombo."],
    "unknown block skipped": ["DECODE_UNKNOWN_BLOCK", "before after"],
    "no id": ["DECODE_NO_ID", "Final answer."],
    "no finish_reason": ["DECODE_NO_FINISH_REASON", "Final answer."],
    "usage as 12.0": ["DECODE_USAGE_DECIMAL", "Final answer."],
    "usage as 1.2e1": ["DECODE_USAGE_EXPONENT", "Final answer."],
    "usage missing": ["DECODE_NO_USAGE", "Final answer."]
};

@test:Config {
    dataProvider: usageCases
}
function testChatUsageTokenForms(string variant, int? inputTokens, int? outputTokens) returns error? {
    json payload = check decodeChat(variant).fromJsonString();
    test:assertEquals(usageTokens(payload, "input_tokens"), inputTokens);
    test:assertEquals(usageTokens(payload, "output_tokens"), outputTokens);
    ai:ChatAssistantMessage response = check toAssistantMessage(payload);
    test:assertEquals(response.content, "Final answer.");
}

function usageCases() returns map<[string, int?, int?]> => {
    "integers": ["NO_ID", 12, 3],
    "decimals": ["USAGE_DECIMAL", 12, 3],
    "exponents": ["USAGE_EXPONENT", 12, 3],
    "missing": ["NO_USAGE", (), ()]
};

@test:Config
function testUsageFallsBackToBilledUnits() {
    json payload = {usage: {billed_units: {input_tokens: 7, output_tokens: 2}}};
    test:assertEquals(usageTokens(payload, "input_tokens"), 7);
    test:assertEquals(usageTokens(payload, "output_tokens"), 2);
    test:assertEquals(usageTokens({usage: {tokens: {input_tokens: 9}, billed_units: {input_tokens: 7}}}, "input_tokens"), 9);
    test:assertEquals(usageTokens({usage: "x"}, "input_tokens"), ());
}

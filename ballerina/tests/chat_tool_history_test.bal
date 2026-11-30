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

// Sends the history after a user message and returns the captured Cohere messages after that user message.
function sentHistory(string marker, ai:ChatMessage[] history) returns json[]|error {
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "What is the weather in Colombo?"}, ...history]);
    map<json> body = check chatBody(marker);
    json[] messages = check body["messages"].ensureType();
    return messages.slice(1);
}

@test:Config
function testAssistantToolCallMapped() returns error? {
    json[] messages = check sentHistory("test-api-key-history-tool-call", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {a: 1}, id: "c1"}]}
            ]);
    test:assertEquals(messages, [
                {
                    role: "assistant",
                    tool_calls: [
                        {id: "c1", 'type: "function", 'function: {name: "getWeather", arguments: string `{"a":1}`}}
                    ]
                }
            ]);
}

@test:Config
function testAssistantToolCallNilArguments() returns error? {
    json[] messages = check sentHistory("test-api-key-history-nil-arguments", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getTime", arguments: (), id: "c1"}]}
            ]);
    test:assertEquals(messages, [
                {
                    role: "assistant",
                    tool_calls: [{id: "c1", 'type: "function", 'function: {name: "getTime", arguments: "{}"}}]
                }
            ]);
}

@test:Config
function testAssistantContentSentAsToolPlan() returns error? {
    json[] messages = check sentHistory("test-api-key-history-tool-plan", [
                {
                    role: ai:ASSISTANT,
                    content: "I will look up the weather.",
                    toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}, id: "c1"}]
                }
            ]);
    test:assertEquals(messages, [
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "c1",
                            'type: "function",
                            'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}
                        }
                    ],
                    tool_plan: "I will look up the weather."
                }
            ]);
}

@test:Config
function testAssistantTwoToolCallsInOrder() returns error? {
    json[] messages = check sentHistory("test-api-key-history-two-calls", [
                {
                    role: ai:ASSISTANT,
                    content: (),
                    toolCalls: [
                        {name: "getWeather", arguments: {city: "Colombo"}, id: "c1"},
                        {name: "getTime", arguments: {zone: "UTC"}, id: "c2"}
                    ]
                }
            ]);
    test:assertEquals(messages, [
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "c1",
                            'type: "function",
                            'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}
                        },
                        {id: "c2", 'type: "function", 'function: {name: "getTime", arguments: string `{"zone":"UTC"}`}}
                    ]
                }
            ]);
}

function toolResultCases() returns map<[string?, string]> {
    return {
        "json content": [string `{"temp":30}`, string `{"temp":30}`],
        "nil content": [(), "null"],
        "empty content": ["", "null"],
        "plain text content": ["It is 30 degrees and sunny.", "It is 30 degrees and sunny."]
    };
}

@test:Config {dataProvider: toolResultCases}
function testFunctionMessageMapped(string? content, string expected) returns error? {
    json[] messages = check sentHistory("test-api-key-history-tool-result", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}, id: "c1"}]},
                {role: "function", name: "getWeather", content, id: "c1"}
            ]);
    test:assertEquals(messages.length(), 2);
    test:assertEquals(messages[1], {role: "tool", tool_call_id: "c1", content: expected});
}

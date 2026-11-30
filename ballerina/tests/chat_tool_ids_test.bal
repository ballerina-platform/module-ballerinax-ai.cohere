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

// Returns the tool_call ids of each assistant message and the tool_call_id of each tool message, in order.
function sentToolCallIds(json[] messages) returns string[]|error {
    string[] ids = [];
    foreach json message in messages {
        map<json> cohereMessage = check message.ensureType();
        if cohereMessage["role"] == "tool" {
            ids.push(check cohereMessage["tool_call_id"].ensureType(string));
            continue;
        }
        json[] toolCalls = check (cohereMessage["tool_calls"] ?: []).ensureType();
        foreach json toolCall in toolCalls {
            map<json> call = check toolCall.ensureType();
            ids.push(check call["id"].ensureType(string));
        }
    }
    return ids;
}

@test:Config
function testMissingToolCallIdSynthesized() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-synthesized", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}}]}
            ]);
    test:assertEquals(messages, [
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "call_getWeather_1",
                            'type: "function",
                            'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}
                        }
                    ]
                }
            ]);
}

@test:Config
function testFunctionMessageTakesSynthesizedId() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-paired", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}}]},
                {role: "function", name: "getWeather", content: string `{"temp":30}`}
            ]);
    test:assertEquals(messages.length(), 2);
    test:assertEquals(messages[1], {role: "tool", tool_call_id: "call_getWeather_1", content: string `{"temp":30}`});
}

@test:Config
function testSameToolCallsPairedFifo() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-fifo", [
                {
                    role: ai:ASSISTANT,
                    content: (),
                    toolCalls: [
                        {name: "getWeather", arguments: {city: "Colombo"}},
                        {name: "getWeather", arguments: {city: "Kandy"}}
                    ]
                },
                {role: "function", name: "getWeather", content: "Colombo: 30"},
                {role: "function", name: "getWeather", content: "Kandy: 24"}
            ]);
    test:assertEquals(check sentToolCallIds(messages),
            ["call_getWeather_1", "call_getWeather_2", "call_getWeather_1", "call_getWeather_2"]);
    test:assertEquals(messages[1], {role: "tool", tool_call_id: "call_getWeather_1", content: "Colombo: 30"});
    test:assertEquals(messages[2], {role: "tool", tool_call_id: "call_getWeather_2", content: "Kandy: 24"});
}

@test:Config
function testInterleavedSameToolCallsPaired() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-interleaved", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}}]},
                {role: "function", name: "getWeather", content: "Colombo: 30"},
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {city: "Kandy"}}]},
                {role: "function", name: "getWeather", content: "Kandy: 24"}
            ]);
    test:assertEquals(check sentToolCallIds(messages),
            ["call_getWeather_1", "call_getWeather_1", "call_getWeather_2", "call_getWeather_2"]);
}

@test:Config
function testDifferentToolsPairedByName() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-by-name", [
                {
                    role: ai:ASSISTANT,
                    content: (),
                    toolCalls: [{name: "getWeather", arguments: {}}, {name: "getTime", arguments: {}}]
                },
                {role: "function", name: "getTime", content: "10:00"},
                {role: "function", name: "getWeather", content: "30"}
            ]);
    test:assertEquals(check sentToolCallIds(messages),
            ["call_getWeather_1", "call_getTime_1", "call_getTime_1", "call_getWeather_1"]);
}

@test:Config
function testOrphanFunctionMessageGetsFreshId() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-orphan", [
                {role: "function", name: "getWeather", content: "30"},
                {role: "function", name: "getWeather", content: "31"}
            ]);
    test:assertEquals(check sentToolCallIds(messages), ["call_getWeather_1", "call_getWeather_2"]);
}

@test:Config
function testOrphanAfterPairedCallGetsFreshId() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-orphan-after", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {}}]},
                {role: "function", name: "getWeather", content: "30"},
                {role: "function", name: "getWeather", content: "31"}
            ]);
    test:assertEquals(check sentToolCallIds(messages), ["call_getWeather_1", "call_getWeather_1", "call_getWeather_2"]);
}

@test:Config
function testGivenToolCallIdsUnchanged() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-given", [
                {
                    role: ai:ASSISTANT,
                    content: (),
                    toolCalls: [{name: "getWeather", arguments: {}, id: "srv_1"}, {name: "getWeather", arguments: {}}]
                },
                {role: "function", name: "getWeather", content: "30", id: "srv_1"},
                {role: "function", name: "getWeather", content: "31"},
                {role: "function", name: "getWeather", content: "32", id: "other"}
            ]);
    test:assertEquals(check sentToolCallIds(messages), ["srv_1", "call_getWeather_1", "srv_1", "call_getWeather_1", "other"]);
}

@test:Config
function testSynthesizedIdSkipsGivenIds() returns error? {
    json[] messages = check sentHistory("test-api-key-ids-collision", [
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {}, id: "call_getWeather_1"}]},
                {role: "function", name: "getWeather", content: "30", id: "call_getWeather_1"},
                {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {}}]},
                {role: "function", name: "getWeather", content: "31"},
                {role: "function", name: "getWeather", content: "32", id: "call_getWeather_3"},
                {role: "function", name: "getWeather", content: "33"}
            ]);
    test:assertEquals(check sentToolCallIds(messages), [
                "call_getWeather_1",
                "call_getWeather_1",
                "call_getWeather_2",
                "call_getWeather_2",
                "call_getWeather_3",
                "call_getWeather_4"
            ]);
}

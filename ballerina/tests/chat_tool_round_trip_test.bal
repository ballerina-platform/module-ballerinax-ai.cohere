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

const TOOL_PLAN = "I will call the requested tools.";

final readonly & json[] cohereWeatherAndTimeTools = [
    {'type: "function", 'function: {name: "getWeather", description: "Gets the weather", parameters: {'type: "object", properties: {}}}},
    {
        'type: "function",
        'function: {
            name: "getTime",
            description: "Gets the time",
            parameters: {'type: "object", properties: {city: {'type: "string"}}}
        }
    }
];

@test:Config
function testSingleToolCallRoundTrip() returns error? {
    string marker = "test-api-key-round-trip-single";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatUserMessage user = {role: ai:USER, content: string `TOOL:getWeather:{"city":"Colombo"}`};
    ai:ChatAssistantMessage toolCall = check provider->chat([user], weatherAndTimeTools);
    ai:FunctionCall[] calls = toolCall.toolCalls ?: [];
    test:assertEquals(calls.length(), 1);
    string id = calls[0].id ?: "";
    test:assertEquals(id, "call_0_getWeather");

    ai:ChatAssistantMessage reply = check provider->chat([
        user,
        toolCall,
        {role: "function", name: "getWeather", content: "TEXT:It is 30 degrees in Colombo.", id}
    ], weatherAndTimeTools);
    test:assertEquals(reply.content, "It is 30 degrees in Colombo.");
    test:assertEquals(reply.toolCalls, ());

    map<json> second = check chatBody(marker, 1);
    test:assertEquals(second["messages"], [
                {role: "user", content: string `TOOL:getWeather:{"city":"Colombo"}`},
                {
                    role: "assistant",
                    tool_calls: [
                        {id, 'type: "function", 'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}}
                    ],
                    tool_plan: TOOL_PLAN
                },
                {role: "tool", tool_call_id: id, content: "TEXT:It is 30 degrees in Colombo."}
            ]);
    test:assertEquals(second["tools"], cohereWeatherAndTimeTools);
    test:assertEquals(second["tools"], (check chatBody(marker))["tools"]);
}

@test:Config
function testParallelToolCallsRoundTrip() returns error? {
    string marker = "test-api-key-round-trip-parallel";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatUserMessage user = {role: ai:USER, content: string `TOOL:getWeather:{"city":"Colombo"}|getTime:{"city":"Kandy"}`};
    ai:ChatAssistantMessage toolCall = check provider->chat([user], weatherAndTimeTools);
    ai:FunctionCall[] calls = toolCall.toolCalls ?: [];
    test:assertEquals(calls.length(), 2);
    string weatherId = calls[0].id ?: "";
    string timeId = calls[1].id ?: "";
    test:assertEquals([weatherId, timeId], ["call_0_getWeather", "call_1_getTime"]);

    ai:ChatAssistantMessage reply = check provider->chat([
        user,
        toolCall,
        {role: "function", name: "getWeather", content: "Sunny", id: weatherId},
        {role: "function", name: "getTime", content: "TEXT:Sunny in Colombo, 10:00 in Kandy.", id: timeId}
    ], weatherAndTimeTools);
    test:assertEquals(reply.content, "Sunny in Colombo, 10:00 in Kandy.");

    map<json> second = check chatBody(marker, 1);
    test:assertEquals(second["messages"], [
                {role: "user", content: string `TOOL:getWeather:{"city":"Colombo"}|getTime:{"city":"Kandy"}`},
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: weatherId,
                            'type: "function",
                            'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}
                        },
                        {id: timeId, 'type: "function", 'function: {name: "getTime", arguments: string `{"city":"Kandy"}`}}
                    ],
                    tool_plan: TOOL_PLAN
                },
                {role: "tool", tool_call_id: weatherId, content: "Sunny"},
                {role: "tool", tool_call_id: timeId, content: "TEXT:Sunny in Colombo, 10:00 in Kandy."}
            ]);
    test:assertEquals(second["tools"], cohereWeatherAndTimeTools);
}

@test:Config
function testAgentInterleavedHistorySent() returns error? {
    string marker = "test-api-key-round-trip-interleaved";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage reply = check provider->chat([
        {role: ai:USER, content: "Weather and time in Colombo?"},
        {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getWeather", arguments: {city: "Colombo"}, id: "c1"}]},
        {role: "function", name: "getWeather", content: "Sunny", id: "c1"},
        {role: ai:ASSISTANT, content: (), toolCalls: [{name: "getTime", arguments: {city: "Colombo"}, id: "c2"}]},
        {role: "function", name: "getTime", content: "TEXT:Sunny, 10:00.", id: "c2"}
    ], weatherAndTimeTools);
    test:assertEquals(reply.content, "Sunny, 10:00.");
    test:assertEquals((check chatBody(marker))["messages"], [
                {role: "user", content: "Weather and time in Colombo?"},
                {
                    role: "assistant",
                    tool_calls: [
                        {id: "c1", 'type: "function", 'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}}
                    ]
                },
                {role: "tool", tool_call_id: "c1", content: "Sunny"},
                {
                    role: "assistant",
                    tool_calls: [
                        {id: "c2", 'type: "function", 'function: {name: "getTime", arguments: string `{"city":"Colombo"}`}}
                    ]
                },
                {role: "tool", tool_call_id: "c2", content: "TEXT:Sunny, 10:00."}
            ]);
}

@test:Config
function testThreeTurnToolLoopKeepsHistory() returns error? {
    string marker = "test-api-key-round-trip-three-turns";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatMessage[] history = [{role: ai:USER, content: string `TOOL:getWeather:{"city":"Colombo"}`}];

    ai:ChatAssistantMessage first = check provider->chat(history, weatherAndTimeTools);
    string firstId = (first.toolCalls ?: [])[0].id ?: "";
    history.push(first, {role: "function", name: "getWeather", content: string `TOOL:getTime:{"city":"Colombo"}`, id: firstId});

    ai:ChatAssistantMessage second = check provider->chat(history, weatherAndTimeTools);
    ai:FunctionCall[] secondCalls = second.toolCalls ?: [];
    test:assertEquals(secondCalls.length(), 1);
    test:assertEquals(secondCalls[0].name, "getTime");
    string secondId = secondCalls[0].id ?: "";
    history.push(second, {role: "function", name: "getTime", content: "TEXT:Sunny, 10:00.", id: secondId});

    ai:ChatAssistantMessage third = check provider->chat(history, weatherAndTimeTools);
    test:assertEquals(third.content, "Sunny, 10:00.");

    test:assertEquals(getCapturedRequests(marker).length(), 3);
    test:assertEquals((check chatBody(marker, 2))["messages"], [
                {role: "user", content: string `TOOL:getWeather:{"city":"Colombo"}`},
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: firstId,
                            'type: "function",
                            'function: {name: "getWeather", arguments: string `{"city":"Colombo"}`}
                        }
                    ],
                    tool_plan: TOOL_PLAN
                },
                {role: "tool", tool_call_id: firstId, content: string `TOOL:getTime:{"city":"Colombo"}`},
                {
                    role: "assistant",
                    tool_calls: [
                        {id: secondId, 'type: "function", 'function: {name: "getTime", arguments: string `{"city":"Colombo"}`}}
                    ],
                    tool_plan: TOOL_PLAN
                },
                {role: "tool", tool_call_id: secondId, content: "TEXT:Sunny, 10:00."}
            ]);
    json[] lastMessages = check (check chatBody(marker, 2))["messages"].ensureType();
    test:assertEquals((check chatBody(marker, 1))["messages"], lastMessages.slice(0, 3));
}

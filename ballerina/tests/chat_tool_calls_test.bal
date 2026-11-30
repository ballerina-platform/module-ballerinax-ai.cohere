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

const INVALID_ARGUMENTS_MESSAGE = "Invalid or malformed arguments received in function call response.";

// Sends one user message carrying the mock script and returns the assistant reply.
function toolCallReply(string marker, string script) returns ai:ChatAssistantMessage|ai:Error {
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    return provider->chat([{role: ai:USER, content: script}]);
}

@test:Config
function testToolCallMapped() returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-single",
            string `TOOL:getWeather:{"city":"Colombo"}`);
    test:assertEquals(reply.toolCalls, [{name: "getWeather", arguments: {city: "Colombo"}, id: "call_0_getWeather"}]);
}

@test:Config
function testParallelToolCallsKeepOrder() returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-parallel",
            string `TOOL:getWeather:{"city":"Colombo"}|getTime:{}|getNews:{"topic":"sports","limit":3}`);
    test:assertEquals(reply.toolCalls, [
                {name: "getWeather", arguments: {city: "Colombo"}, id: "call_0_getWeather"},
                {name: "getTime", arguments: {}, id: "call_1_getTime"},
                {name: "getNews", arguments: {topic: "sports", 'limit: 3}, id: "call_2_getNews"}
            ]);
}

function emptyArgumentScripts() returns string[][] {
    return [["TOOL:getTime:"], ["TOOL:getTime:{}"], ["TOOL:getTime:null"], ["DECODE_TOOL_NO_ARGUMENTS"]];
}

@test:Config {dataProvider: emptyArgumentScripts}
function testEmptyToolArguments(string script) returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-empty-arguments", script);
    ai:FunctionCall[] toolCalls = check reply.toolCalls.ensureType();
    test:assertEquals(toolCalls.length(), 1);
    test:assertEquals(toolCalls[0].name, "getTime");
    test:assertEquals(toolCalls[0].arguments, {});
}

@test:Config
function testToolCallWithoutIdHasNoId() returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-no-id", "DECODE_TOOL_NO_ID");
    ai:FunctionCall[] toolCalls = check reply.toolCalls.ensureType();
    test:assertEquals(toolCalls.length(), 1);
    test:assertEquals(toolCalls[0].name, "getTime");
    test:assertEquals(toolCalls[0].arguments, {zone: "UTC"});
    test:assertEquals(toolCalls[0].id, ());
    test:assertFalse(toolCalls[0].hasKey("id"));
}

@test:Config
function testNestedToolArgumentsPreserved() returns error? {
    string arguments = string `{"trip":{"city":"Kandy","days":3,"budget":-12,"tags":["hills","tea"]},`
        + string `"stops":[{"name":"a","open":true},null,[1,2]],"pets":false,"note":null,"empty":{}}`;
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-nested", "TOOL:planTrip:" + arguments);
    ai:FunctionCall[] toolCalls = check reply.toolCalls.ensureType();
    test:assertEquals(toolCalls[0].arguments, {
                                                  trip: {city: "Kandy", days: 3, budget: -12, tags: ["hills", "tea"]},
                                                  stops: [{name: "a", open: true}, (), [1, 2]],
                                                  pets: false,
                                                  note: (),
                                                  empty: {}
                                              });
}

@test:Config
function testDecimalToolArgumentPreserved() returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-decimal",
            string `TOOL:convert:{"amount":2.5}`);
    ai:FunctionCall[] toolCalls = check reply.toolCalls.ensureType();
    map<json> arguments = check toolCalls[0].arguments.ensureType();
    test:assertEquals(arguments["amount"].toString(), "2.5");
}

function invalidArgumentScripts() returns string[][] {
    return [
        [string `TOOL:getWeather:{"city":`],
        ["TOOL:getWeather:not json"],
        ["TOOL:getWeather:[1,2]"],
        [string `TOOL:getWeather:"Colombo"`],
        ["TOOL:getWeather:42"]
    ];
}

@test:Config {dataProvider: invalidArgumentScripts}
function testInvalidToolArguments(string script) returns error? {
    ai:ChatAssistantMessage|ai:Error reply = toolCallReply("test-api-key-tool-call-invalid-arguments", script);
    if reply is ai:LlmError {
        test:assertFalse(reply is ai:LlmConnectionError);
        test:assertEquals(reply.message(), INVALID_ARGUMENTS_MESSAGE);
    } else {
        test:assertFail("expected ai:LlmError for " + script);
    }
}

@test:Config
function testTextContentReturnedWithToolCalls() returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-with-text", "DECODE_TOOL_WITH_TEXT");
    test:assertEquals(reply.content, "Checking now.");
    test:assertEquals(reply.toolCalls, [{name: "getTime", arguments: {}, id: "c1"}]);
}

@test:Config
function testToolPlanUsedWhenNoTextContent() returns error? {
    ai:ChatAssistantMessage reply = check toolCallReply("test-api-key-tool-call-plan", "TOOL:getTime:{}");
    test:assertEquals(reply.content, "I will call the requested tools.");
    test:assertEquals(reply.toolCalls, [{name: "getTime", arguments: {}, id: "call_0_getTime"}]);
}

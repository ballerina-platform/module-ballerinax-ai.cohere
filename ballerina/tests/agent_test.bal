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

final ai:SystemPrompt agentSystemPrompt = {role: "Weather assistant", instructions: "Use the tools to answer."};

isolated string[] agentToolArguments = [];

// The tool results start with "TEXT:" so the mock answers the next request with that text.
@ai:AgentTool
isolated function getAgentWeather(string city) returns string {
    lock {
        agentToolArguments.push("weather:" + city);
    }
    return string `TEXT:It is sunny in ${city}.`;
}

@ai:AgentTool
isolated function getAgentTime(string city) returns string {
    lock {
        agentToolArguments.push("time:" + city);
    }
    return string `TEXT:It is noon in ${city}.`;
}

@ai:AgentTool {name: "getTime", description: "Gets the time in a zone"}
isolated function getAgentZoneTime(string zone) returns string {
    lock {
        agentToolArguments.push("zone:" + zone);
    }
    return string `TEXT:It is noon in ${zone}.`;
}

isolated function clearAgentToolArguments() {
    lock {
        agentToolArguments = [];
    }
}

isolated function readAgentToolArguments() returns string[] {
    lock {
        return agentToolArguments.clone();
    }
}

@test:Config {groups: ["agent"]}
function testAgentRunsToolAndReturnsFinalText() returns error? {
    string marker = "test-api-key-agent-single";
    clearCapturedRequests(marker);
    clearAgentToolArguments();
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Agent agent = check new (systemPrompt = agentSystemPrompt, model = provider, tools = [getAgentWeather]);
    string query = string `TOOL:getAgentWeather:{"city":"Colombo"}`;

    string answer = check agent.run(query);
    test:assertEquals(answer, "It is sunny in Colombo.");
    test:assertEquals(readAgentToolArguments(), ["weather:Colombo"]);

    CapturedRequest[] requests = getCapturedRequests(marker);
    test:assertEquals(requests.length(), 2);
    map<json> first = check chatBody(marker);
    json[] firstMessages = check first["messages"].ensureType();
    test:assertEquals(firstMessages.length(), 2);
    test:assertEquals(check firstMessages[0].role, "system");
    test:assertEquals(firstMessages[1], {role: "user", content: query});
    json[] tools = check first["tools"].ensureType();
    test:assertEquals(tools.length(), 1);
    test:assertEquals(check tools[0].'function.name, "getAgentWeather");
    map<json> properties = check (check tools[0].'function.parameters.properties).ensureType();
    test:assertEquals(properties.keys(), ["city"]);

    map<json> second = check chatBody(marker, 1);
    json[] messages = check second["messages"].ensureType();
    test:assertEquals(messages.slice(0, 2), firstMessages);
    test:assertEquals(messages.slice(2), [
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "call_0_getAgentWeather",
                            'type: "function",
                            'function: {name: "getAgentWeather", arguments: string `{"city":"Colombo"}`}
                        }
                    ]
                },
                {role: "tool", tool_call_id: "call_0_getAgentWeather", content: "TEXT:It is sunny in Colombo."}
            ]);
    test:assertEquals(second["tools"], first["tools"]);
}

@test:Config {groups: ["agent"]}
function testAgentParallelToolCallsInterleaved() returns error? {
    string marker = "test-api-key-agent-parallel";
    clearCapturedRequests(marker);
    clearAgentToolArguments();
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Agent agent = check new (systemPrompt = agentSystemPrompt, model = provider,
        tools = [getAgentWeather, getAgentTime]
    );

    string answer = check agent.run(string `TOOL:getAgentWeather:{"city":"Colombo"}|getAgentTime:{"city":"Kandy"}`);
    test:assertEquals(answer, "It is noon in Kandy.");
    test:assertEquals(readAgentToolArguments().sort(), ["time:Kandy", "weather:Colombo"]);

    test:assertEquals(getCapturedRequests(marker).length(), 2);
    json[] messages = check (check chatBody(marker, 1))["messages"].ensureType();
    test:assertEquals(messages.length(), 6);
    test:assertEquals(messages.slice(2), [
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "call_0_getAgentWeather",
                            'type: "function",
                            'function: {name: "getAgentWeather", arguments: string `{"city":"Colombo"}`}
                        }
                    ]
                },
                {role: "tool", tool_call_id: "call_0_getAgentWeather", content: "TEXT:It is sunny in Colombo."},
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "call_1_getAgentTime",
                            'type: "function",
                            'function: {name: "getAgentTime", arguments: string `{"city":"Kandy"}`}
                        }
                    ]
                },
                {role: "tool", tool_call_id: "call_1_getAgentTime", content: "TEXT:It is noon in Kandy."}
            ]);
}

@test:Config {groups: ["agent"]}
function testAgentToolCallWithoutIdUsesSynthesizedId() returns error? {
    string marker = "test-api-key-agent-no-id";
    clearCapturedRequests(marker);
    clearAgentToolArguments();
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Agent agent = check new (systemPrompt = agentSystemPrompt, model = provider, tools = [getAgentZoneTime]);

    string answer = check agent.run("DECODE_TOOL_NO_ID");
    test:assertEquals(answer, "It is noon in UTC.");
    test:assertEquals(readAgentToolArguments(), ["zone:UTC"]);

    json[] messages = check (check chatBody(marker, 1))["messages"].ensureType();
    test:assertEquals(messages.slice(2), [
                {
                    role: "assistant",
                    tool_calls: [
                        {
                            id: "call_getTime_1",
                            'type: "function",
                            'function: {name: "getTime", arguments: string `{"zone":"UTC"}`}
                        }
                    ]
                },
                {role: "tool", tool_call_id: "call_getTime_1", content: "TEXT:It is noon in UTC."}
            ]);
}

const STRUCTURED_RESULT_TOOL = "__ballerina_ai_structured_result__";

type AgentWeatherReport record {|
    string city;
    int temperature;
    string[] conditions;
|};

@test:Config {groups: ["agent"]}
function testAgentTypedOutputThroughStructuredResultTool() returns error? {
    string marker = "test-api-key-agent-typed";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Agent agent = check new (systemPrompt = agentSystemPrompt, model = provider, tools = [getAgentWeather]);
    string arguments = string `{"city":"Colombo","temperature":30,"conditions":["sunny","humid"]}`;

    AgentWeatherReport report = check agent.run(string `TOOL:${STRUCTURED_RESULT_TOOL}:${arguments}`);
    test:assertEquals(report, {city: "Colombo", temperature: 30, conditions: ["sunny", "humid"]});

    test:assertEquals(getCapturedRequests(marker).length(), 1);
    json[] tools = check (check chatBody(marker))["tools"].ensureType();
    test:assertEquals(tools.length(), 2);
    test:assertEquals(check tools[0].'function.name, "getAgentWeather");
    test:assertEquals(check tools[1].'function.name, STRUCTURED_RESULT_TOOL);
    test:assertEquals(check tools[1].'type, "function");
    map<json> properties = check (check tools[1].'function.parameters.properties).ensureType();
    test:assertEquals(properties.keys().sort(), ["city", "conditions", "temperature"]);
}

@test:Config {groups: ["agent"]}
function testAgentToolThenStructuredResult() returns error? {
    string marker = "test-api-key-agent-typed-after-tool";
    clearCapturedRequests(marker);
    clearAgentToolArguments();
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Agent agent = check new (systemPrompt = agentSystemPrompt, model = provider, tools = [getAgentStructuredWeather]);

    AgentWeatherReport report = check agent.run(string `TOOL:getAgentStructuredWeather:{"city":"Kandy"}`);
    test:assertEquals(report, {city: "Kandy", temperature: 24, conditions: ["cloudy"]});
    test:assertEquals(readAgentToolArguments(), ["structured:Kandy"]);

    test:assertEquals(getCapturedRequests(marker).length(), 2);
    json[] messages = check (check chatBody(marker, 1))["messages"].ensureType();
    test:assertEquals(check messages[messages.length() - 1].tool_call_id, "call_0_getAgentStructuredWeather");
    test:assertEquals((check chatBody(marker, 1))["tools"], (check chatBody(marker))["tools"]);
}

@test:Config {groups: ["agent"]}
function testAgentWrappedTypedOutput() returns error? {
    string marker = "test-api-key-agent-typed-int";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Agent agent = check new (systemPrompt = agentSystemPrompt, model = provider, tools = [getAgentWeather]);

    int temperature = check agent.run(string `TOOL:${STRUCTURED_RESULT_TOOL}:{"result":30}`);
    test:assertEquals(temperature, 30);

    // The Agent's wrapper schema is sent unchanged.
    json[] tools = check (check chatBody(marker))["tools"].ensureType();
    test:assertEquals(check tools[1].'function.parameters, {'type: "object", properties: {result: {'type: "integer"}}});
}

// Returns a mock script that makes the next reply call the structured-result tool.
@ai:AgentTool
isolated function getAgentStructuredWeather(string city) returns string {
    lock {
        agentToolArguments.push("structured:" + city);
    }
    return string `TOOL:${STRUCTURED_RESULT_TOOL}:{"city":"${city}","temperature":24,"conditions":["cloudy"]}`;
}

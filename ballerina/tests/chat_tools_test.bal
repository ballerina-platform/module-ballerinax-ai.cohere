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

// Sends one user message with the tools and returns the `tools` value of the captured request body.
function sentTools(string marker, ai:ChatCompletionFunctions[] tools) returns json|error {
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], tools);
    map<json> body = check chatBody(marker);
    return body["tools"];
}

@test:Config
function testToolDefinitionMapped() returns error? {
    map<json> parameters = {
        'type: "object",
        properties: {city: {'type: "string", description: "The city"}},
        required: ["city"]
    };
    json tools = check sentTools("test-api-key-tools-single",
            [{name: "getWeather", description: "Gets the weather", parameters}]);
    test:assertEquals(tools, [
                {
                    'type: "function",
                    'function: {name: "getWeather", description: "Gets the weather", parameters}
                }
            ]);
}

@test:Config
function testToolDefinitionWithoutParameters() returns error? {
    json tools = check sentTools("test-api-key-tools-no-parameters",
            [{name: "getTime", description: "Gets the time"}]);
    test:assertEquals(tools, [
                {
                    'type: "function",
                    'function: {
                        name: "getTime",
                        description: "Gets the time",
                        parameters: {'type: "object", properties: {}}
                    }
                }
            ]);
}

@test:Config
function testToolDefinitionsKeepOrder() returns error? {
    json tools = check sentTools("test-api-key-tools-order", [
                {name: "zeta", description: "Third alphabetically, first given"},
                {name: "alpha", description: "First alphabetically, second given"},
                {name: "mid", description: "Second alphabetically, third given", parameters: {'type: "object"}}
            ]);
    json[] toolList = check tools.ensureType();
    test:assertEquals(toolList.length(), 3);
    string[] names = from json tool in toolList
        select check tool.'function.name.ensureType(string);
    test:assertEquals(names, ["zeta", "alpha", "mid"]);
    test:assertEquals(toolList[2], {
                                       'type: "function",
                                       'function: {
                                           name: "mid",
                                           description: "Second alphabetically, third given",
                                           parameters: {'type: "object"}
                                       }
                                   });
}

@test:Config
function testEmptyToolsOmitted() returns error? {
    string marker = "test-api-key-tools-empty";
    json tools = check sentTools(marker, []);
    test:assertEquals(tools, ());
    map<json> body = check chatBody(marker);
    test:assertFalse(body.hasKey("tools"));
    test:assertFalse(body.hasKey("strict_tools"));
}

@test:Config
function testNestedToolSchemaUnchanged() returns error? {
    map<json> parameters = {
        'type: "object",
        properties: {
            'order: {
                'type: "object",
                properties: {
                    items: {
                        'type: "array",
                        items: {
                            'type: "object",
                            properties: {
                                sku: {'type: "string"},
                                quantity: {'type: "integer", minimum: 1},
                                size: {'type: "string", 'enum: ["S", "M", "L"]}
                            },
                            required: ["sku", "quantity"]
                        }
                    },
                    priority: {'type: "string", 'enum: ["low", "high"]}
                },
                required: ["items"]
            }
        },
        required: ["order"],
        additionalProperties: false
    };
    json tools = check sentTools("test-api-key-tools-nested",
            [{name: "placeOrder", description: "Places an order", parameters}]);
    json[] toolList = check tools.ensureType();
    test:assertEquals(toolList.length(), 1);
    test:assertEquals(toolList[0].'function.parameters, parameters);
    test:assertEquals(toolList[0].'type, "function");
}

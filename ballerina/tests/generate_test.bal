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

type GenPerson record {|
    string name;
    int age;
|};

type GenAddress record {|
    string city;
    string zip?;
|};

type GenProfile record {|
    string name;
    string nickname?;
    GenAddress address;
    GenAddress[] previous;
    string[] tags;
|};

final map<json> & readonly GEN_PERSON_SCHEMA = {
    "type": "object",
    "required": ["age", "name"],
    "properties": {"name": {"type": "string"}, "age": {"type": "integer", "format": "int64"}}
};

@test:Config
function testGenerateRecordSendsSchemaAsGetResultsTool() returns error? {
    string marker = "test-api-key-generate-schema";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson _ = check provider->generate(`TOOL:getResults:{"name": "Alice", "age": 30}`);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["tools"], [
                {
                    'type: "function",
                    'function: {
                        name: "getResults",
                        description: "Tool to call with the response from a large language model (LLM) for a user prompt.",
                        parameters: GEN_PERSON_SCHEMA
                    }
                }
            ]);
}

@test:Config
function testGenerateRecordSchemaComesFromCompilerPlugin() {
    test:assertEquals(GenPerson.@ai:JsonSchema, GEN_PERSON_SCHEMA);
}

@test:Config
function testGenerateRecordRequestBody() returns error? {
    string marker = "test-api-key-generate-body";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string prompt = string `TOOL:getResults:{"name": "Alice", "age": 30}`;
    GenPerson _ = check provider->generate(`${prompt}`);
    test:assertEquals(check chatBody(marker), {
                                                  model: "command-a-03-2025",
                                                  messages: [{role: "user", content: prompt}],
                                                  'stream: false,
                                                  max_tokens: 4096,
                                                  tools: [
                                                      {
                                                          'type: "function",
                                                          'function: {
                                                              name: "getResults",
                                                              description: "Tool to call with the response from a large language model (LLM) for a user prompt.",
                                                              parameters: GEN_PERSON_SCHEMA
                                                          }
                                                      }
                                                  ],
                                                  tool_choice: "REQUIRED"
                                              });
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

@test:Config
function testGenerateRecordReturnsTypedValue() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-typed", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson person = check provider->generate(`TOOL:getResults:{"name": "Alice", "age": 30}`);
    test:assertEquals(person, {name: "Alice", age: 30});
}

@test:Config
function testGenerateNestedRecordWithOptionalFields() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-nested", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenProfile full = check provider->generate(`TOOL:getResults:{"name": "Bob", "nickname": "B",
        "address": {"city": "Colombo", "zip": "00100"}, "previous": [{"city": "Kandy"}, {"city": "Galle", "zip": "80000"}],
        "tags": ["a", "b"]}`);
    test:assertEquals(full, {
                                name: "Bob",
                                nickname: "B",
                                address: {city: "Colombo", zip: "00100"},
                                previous: [{city: "Kandy"}, {city: "Galle", zip: "80000"}],
                                tags: ["a", "b"]
                            });

    GenProfile minimal = check provider->generate(
        `TOOL:getResults:{"name": "Eve", "address": {"city": "Jaffna"}, "previous": [], "tags": []}`);
    test:assertEquals(minimal, {name: "Eve", address: {city: "Jaffna"}, previous: [], tags: []});
    test:assertFalse(minimal.hasKey("nickname"));
    test:assertFalse(minimal.address.hasKey("zip"));
}

@test:Config
function testGenerateNestedRecordSchema() returns error? {
    string marker = "test-api-key-generate-nested-schema";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenProfile _ = check provider->generate(
        `TOOL:getResults:{"name": "Eve", "address": {"city": "Jaffna"}, "previous": [], "tags": []}`);
    map<json> body = check chatBody(marker);
    json[] tools = check body["tools"].ensureType();
    json parameters = check tools[0].'function.parameters;
    test:assertEquals(parameters, GenProfile.@ai:JsonSchema);
    test:assertEquals(check parameters.required, ["address", "name", "previous", "tags"]);
}

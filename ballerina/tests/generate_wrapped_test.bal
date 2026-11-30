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

enum GenColor {
    GEN_RED = "red",
    GEN_GREEN = "green"
}

type GenInts int[];

type GenStrings string[];

type GenPeople GenPerson[];

type GenIntOrString int|string;

function wrappedTargets() returns map<[typedesc<json>, string, json, anydata]> => {
    "int": [int, "42", {"type": "integer"}, 42],
    "boolean": [boolean, "true", {"type": "boolean"}, true],
    "decimal": [decimal, "12.75", {"type": "number"}, 12.75d],
    "float": [float, "0.5", {"type": "number"}, 0.5f],
    "int[]": [GenInts, "[1, 2, 3]", {"type": "array", "items": {"type": "integer"}}, [1, 2, 3]],
    "string[]": [GenStrings, "[\"a\", \"b\"]", {"type": "array", "items": {"type": "string"}}, ["a", "b"]],
    "record[]": [
        GenPeople,
        "[{\"name\": \"Alice\", \"age\": 30}, {\"name\": \"Bob\", \"age\": 4}]",
        {"type": "array", "items": GEN_PERSON_SCHEMA},
        [{name: "Alice", age: 30}, {name: "Bob", age: 4}]
    ],
    "enum": [GenColor, "\"green\"", {"type": "string"}, GEN_GREEN],
    "union int": [GenIntOrString, "7", {"anyOf": [{"type": "integer"}, {"type": "string"}]}, 7],
    "union string": [GenIntOrString, "\"seven\"", {"anyOf": [{"type": "integer"}, {"type": "string"}]}, "seven"]
};

@test:Config {dataProvider: wrappedTargets}
function testGenerateWrapsNonObjectTarget(typedesc<json> td, string result, json resultSchema, anydata expected)
        returns error? {
    string marker = "test-api-key-generate-wrapped";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    anydata value = check provider->generate(`TOOL:getResults:{"result": ${result}}`, td);
    test:assertEquals(value, expected);
    map<json> body = check chatBody(marker);
    json[] tools = check body["tools"].ensureType();
    test:assertEquals(tools.length(), 1);
    test:assertEquals(check tools[0].'function.name, "getResults");
    test:assertEquals(check tools[0].'function.parameters, {
                                                               "type": "object",
                                                               "properties": {"result": resultSchema},
                                                               "required": ["result"]
                                                           });
    test:assertEquals(body["tool_choice"], "REQUIRED");
}

@test:Config
function testGenerateWrappedTargetsWithStaticTypes() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-wrapped-static", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    int count = check provider->generate(`TOOL:getResults:{"result": 42}`);
    test:assertEquals(count, 42);
    boolean flag = check provider->generate(`TOOL:getResults:{"result": false}`);
    test:assertFalse(flag);
    decimal price = check provider->generate(`TOOL:getResults:{"result": 12.75}`);
    test:assertEquals(price, 12.75d);
    float ratio = check provider->generate(`TOOL:getResults:{"result": 0.5}`);
    test:assertEquals(ratio, 0.5f);
    int[] numbers = check provider->generate(`TOOL:getResults:{"result": [1, 2, 3]}`);
    test:assertEquals(numbers, [1, 2, 3]);
    string[] words = check provider->generate(`TOOL:getResults:{"result": ["a", "b"]}`);
    test:assertEquals(words, ["a", "b"]);
    GenPerson[] people = check provider->generate(`TOOL:getResults:{"result": [{"name": "Alice", "age": 30}]}`);
    test:assertEquals(people, [{name: "Alice", age: 30}]);
    GenColor color = check provider->generate(`TOOL:getResults:{"result": "red"}`);
    test:assertEquals(color, GEN_RED);
    int|string id = check provider->generate(`TOOL:getResults:{"result": "A-1"}`);
    test:assertEquals(id, "A-1");
}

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

function assertInvalidGeneration(anydata|ai:Error result, string expectedPart) {
    if result !is ai:LlmInvalidGenerationError {
        test:assertFail(string `expected ai:LlmInvalidGenerationError, got ${result is error ? result.message() :
                    result.toString()}`);
    }
    test:assertTrue(result.message().includes(expectedPart), result.message());
}

@test:Config
function testGenerateTextWithoutToolCall() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-no-tool", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson|ai:Error person = provider->generate(`TEXT:just some text`);
    assertInvalidGeneration(person, "did not call the 'getResults' tool");
}

@test:Config
function testGenerateUsesGetResultsAfterOtherTool() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-second-tool", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson person = check provider->generate(
        `TOOL:lookup:{"name": "Wrong", "age": 1}|getResults:{"name": "Bob", "age": 4}`);
    test:assertEquals(person, {name: "Bob", age: 4});
}

@test:Config
function testGenerateFallsBackToFirstToolCall() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-first-tool", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson person = check provider->generate(`TOOL:lookup:{"name": "Carl", "age": 5}`);
    test:assertEquals(person, {name: "Carl", age: 5});
    GenPerson first = check provider->generate(`TOOL:lookup:{"name": "Dana", "age": 6}|other:{"x": 1}`);
    test:assertEquals(first, {name: "Dana", age: 6});
    GenPerson|ai:Error invalid = provider->generate(`TOOL:lookup:{"x": 1}`);
    assertInvalidGeneration(invalid, "GenPerson");
}

function invalidToolArguments() returns map<[string]> => {
    "truncated object": ["TOOL:getResults:{\"name\": "],
    "not json": ["TOOL:getResults:not json"],
    "empty": ["TOOL:getResults:"]
};

@test:Config {dataProvider: invalidToolArguments}
function testGenerateInvalidJsonArguments(string trigger) returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-invalid-json", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson|ai:Error person = provider->generate(`${trigger}`);
    assertInvalidGeneration(person, "arguments are not valid JSON.");
    if person is ai:Error {
        test:assertFalse(person.message().includes("maxTokens"), person.message());
    }
}

@test:Config
function testGenerateTruncatedArgumentsAtMaxTokens() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-max-tokens", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson|ai:Error person = provider->generate(`DECODE_TOOL_TRUNCATED_MAX_TOKENS`);
    assertInvalidGeneration(person, "cut off at 'maxTokens'; increase 'maxTokens'.");
}

@test:Config
function testGenerateWrappedTargetWithoutResult() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-no-result", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    int|ai:Error count = provider->generate(`TOOL:getResults:{"value": 3}`);
    assertInvalidGeneration(count, "have no 'result' field");
    int[]|ai:Error counts = provider->generate(`TOOL:getResults:[1, 2]`);
    assertInvalidGeneration(counts, "have no 'result' field");
}

@test:Config
function testGenerateWrongArgumentType() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-wrong-type", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson|ai:Error person = provider->generate(`TOOL:getResults:{"name": "Al", "age": "thirty"}`);
    assertInvalidGeneration(person, "GenPerson");
    int|ai:Error count = provider->generate(`TOOL:getResults:{"result": "three"}`);
    assertInvalidGeneration(count, "int");
}

function generateStatusErrors() returns map<[string, boolean]> => {
    "400": ["STATUS_400:invalid request: bad", false],
    "401": ["STATUS_401:invalid api token", false],
    "429": ["STATUS_429:too many requests", true],
    "503": ["STATUS_503:unavailable", true]
};

@test:Config {dataProvider: generateStatusErrors}
function testGenerateStatusErrors(string trigger, boolean connectionError) returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-status", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string code = trigger.substring(7, 10);
    GenPerson|ai:Error person = provider->generate(`${trigger}`);
    string|ai:Error text = provider->generate(`${trigger}`);
    foreach anydata|ai:Error result in [person, text] {
        if result !is ai:LlmError {
            test:assertFail("expected an ai:LlmError");
        }
        test:assertEquals(result is ai:LlmConnectionError, connectionError);
        test:assertFalse(result is ai:LlmInvalidGenerationError);
        test:assertTrue(result.message().startsWith(string `Cohere API request failed with status ${code}: `),
                result.message());
        if code == "401" {
            test:assertTrue(result.message().endsWith("; check the API key for http://localhost:9090"),
                    result.message());
            test:assertFalse(result.message().includes("test-api-key-generate-err-status"), result.message());
        }
    }
}

@test:Config
function testGenerateTimeout() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-timeout", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL,
        timeout = 1
    );
    GenPerson|ai:Error person = provider->generate(`SLOW`);
    test:assertTrue(person is ai:LlmConnectionError);
    string|ai:Error text = provider->generate(`SLOW`);
    test:assertTrue(text is ai:LlmConnectionError);
}

@test:Config
function testGenerateFinishReasonError() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-err-finish", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    GenPerson|ai:Error person = provider->generate(`FINISH:ERROR:failed`);
    test:assertTrue(person is ai:LlmInvalidResponseError);
    string|ai:Error text = provider->generate(`FINISH:ERROR:failed`);
    test:assertTrue(text is ai:LlmInvalidResponseError);
    if text is ai:Error {
        test:assertEquals(text.message(), "The Cohere model stopped with finish reason 'ERROR'.");
    }
    GenPerson|ai:Error timedOut = provider->generate(`FINISH:TIMEOUT:late`);
    test:assertTrue(timedOut is ai:LlmConnectionError);
}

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

@test:Config
function testChatMaxTokensDefault() returns error? {
    string marker = "test-api-key-chat-max-tokens-default";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    test:assertEquals((check chatBody(marker))["max_tokens"], 4096);
}

@test:Config {
    dataProvider: validChatMaxTokens
}
function testValidChatMaxTokens(int maxTokens) returns error? {
    string marker = string `test-api-key-chat-max-tokens-${maxTokens}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, maxTokens = maxTokens);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    test:assertEquals(getCapturedRequests(marker).length(), 1);
    test:assertEquals((check chatBody(marker))["max_tokens"], maxTokens);
}

function validChatMaxTokens() returns map<[int]> => {
    "1": [1],
    "8000": [8000],
    "64000": [64000]
};

@test:Config {
    dataProvider: invalidChatMaxTokens
}
function testInvalidChatMaxTokens(int maxTokens) {
    string marker = string `test-api-key-chat-invalid-max-tokens-${maxTokens}`;
    clearCapturedRequests(marker);
    ModelProvider|ai:Error provider = new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, maxTokens = maxTokens);
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for maxTokens ${maxTokens}`);
    }
    test:assertTrue(provider.message().includes("maxTokens"), provider.message());
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function invalidChatMaxTokens() returns map<[int]> => {
    "0": [0],
    "-1": [-1]
};

@test:Config
function testChatTemperatureUnset() returns error? {
    string marker = "test-api-key-chat-temperature-unset";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, temperature = ());
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    test:assertFalse((check chatBody(marker)).hasKey("temperature"));
}

@test:Config {
    dataProvider: validChatTemperatures
}
function testValidChatTemperature(decimal temperature) returns error? {
    string marker = string `test-api-key-chat-temperature-${temperature}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, temperature = temperature);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    json sent = (check chatBody(marker))["temperature"];
    if sent is decimal {
        test:assertEquals(sent, temperature);
    } else if sent is float {
        test:assertEquals(sent, <float>temperature);
    } else if sent is int {
        test:assertEquals(<decimal>sent, temperature);
    } else {
        test:assertFail(string `temperature was not sent as a JSON number: ${sent.toJsonString()}`);
    }
}

function validChatTemperatures() returns map<[decimal]> => {
    "0.0": [0.0d],
    "0.3": [0.3d],
    "1.0": [1.0d],
    "1.5": [1.5d]
};

@test:Config
function testNegativeChatTemperature() {
    string marker = "test-api-key-chat-temperature-negative";
    clearCapturedRequests(marker);
    ModelProvider|ai:Error provider = new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, temperature = -0.1d);
    if provider !is ai:Error {
        test:assertFail("expected an ai:Error for temperature -0.1");
    }
    test:assertEquals(provider.message(), "'temperature' must be 0 or more, but was -0.1.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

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
function testStrictToolsUnset() returns error? {
    string marker = "test-api-key-strict-unset";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], weatherTools);
    map<json> body = check chatBody(marker);
    test:assertTrue(body.hasKey("tools"));
    test:assertFalse(body.hasKey("strict_tools"));
}

@test:Config {dataProvider: strictToolsWithTools}
function testStrictToolsSent(boolean strictTools, int toolCount) returns error? {
    string marker = "test-api-key-strict-sent";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, strictTools = strictTools);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], toolCount == 1 ? weatherTools : weatherAndTimeTools);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["strict_tools"], strictTools);
    json[] tools = check body["tools"].ensureType();
    test:assertEquals(tools.length(), toolCount);
}

function strictToolsWithTools() returns map<[boolean, int]> => {
    "true with one tool": [true, 1],
    "false with one tool": [false, 1],
    "true with two tools": [true, 2],
    "false with two tools": [false, 2]
};

@test:Config {dataProvider: strictToolsValues}
function testStrictToolsOmittedWithoutTools(boolean? strictTools) returns error? {
    string marker = "test-api-key-strict-no-tools";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, strictTools = strictTools);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    _ = check provider->chat([{role: ai:USER, content: "hi"}], []);
    foreach int index in 0 ..< 2 {
        map<json> body = check chatBody(marker, index);
        test:assertFalse(body.hasKey("strict_tools"));
        test:assertFalse(body.hasKey("tools"));
    }
}

function strictToolsValues() returns map<[boolean?]> => {
    "unset": [()],
    "true": [true],
    "false": [false]
};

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
function testModelProviderAsAiModelProvider() returns error? {
    string marker = "test-api-key-chat-contract";
    clearCapturedRequests(marker);
    ai:ModelProvider provider = check new ModelProvider(marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage response = check provider->chat([{role: ai:USER, content: "TEXT:contract ok"}]);
    test:assertEquals(response, <ai:ChatAssistantMessage>{role: ai:ASSISTANT, content: "contract ok", toolCalls: ()});
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

@test:Config
function testChatInitDefaults() returns error? {
    string marker = "test-api-key-chat-defaults";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["model"], "command-a-03-2025");
    test:assertEquals(body["max_tokens"], 4096);
    // A blank API key is rejected only for the Cohere API URL, so this shows the init default is that URL.
    ModelProvider|ai:Error defaultUrlProvider = new ("", COMMAND_A_03_2025);
    if defaultUrlProvider !is ai:Error {
        test:assertFail("expected an ai:Error for a blank API key with the default service URL");
    }
    test:assertEquals(defaultUrlProvider.message(), "'apiKey' must not be empty when using the Cohere API service URL.");
}

@test:Config {
    dataProvider: chatModelNames
}
function testChatModelNameSentUnchanged(string modelType) returns error? {
    string marker = "test-api-key-chat-model-" + modelType;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, modelType, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["model"], modelType);
}

function chatModelNames() returns map<[string]> => {
    "command-a-plus-05-2026": [COMMAND_A_PLUS_05_2026],
    "command-a-03-2025": [COMMAND_A_03_2025],
    "command-a-reasoning-08-2025": [COMMAND_A_REASONING_08_2025],
    "command-a-vision-07-2025": [COMMAND_A_VISION_07_2025],
    "command-a-translate-08-2025": [COMMAND_A_TRANSLATE_08_2025],
    "command-r7b-12-2024": [COMMAND_R7B_12_2024],
    "command-r-plus-08-2024": [COMMAND_R_PLUS_08_2024],
    "command-r-08-2024": [COMMAND_R_08_2024],
    "custom model": ["command-custom-x"]
};

@test:Config
function testChatModelNamesCoverEnum() {
    string[] covered = from [string] [modelType] in chatModelNames()
        select modelType;
    foreach string name in [
        COMMAND_A_PLUS_05_2026,
        COMMAND_A_03_2025,
        COMMAND_A_REASONING_08_2025,
        COMMAND_A_VISION_07_2025,
        COMMAND_A_TRANSLATE_08_2025,
        COMMAND_R7B_12_2024,
        COMMAND_R_PLUS_08_2024,
        COMMAND_R_08_2024
    ] {
        test:assertTrue(covered.indexOf(name) !is (), name);
    }
}

@test:Config {
    dataProvider: blankChatModelTypes
}
function testBlankChatModelTypeFailsAtInit(string modelType) {
    ModelProvider|ai:Error provider = new ("test-api-key", modelType, serviceUrl = MOCK_SERVICE_URL);
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for modelType '${modelType}'`);
    }
    test:assertEquals(provider.message(), "'modelType' must not be empty.");
}

function blankChatModelTypes() returns map<[string]> => {
    "empty": [""],
    "whitespace": ["  "]
};

@test:Config {
    dataProvider: blankAuthWithCohereUrl
}
function testChatBlankAuthWithCohereUrlFailsAtInit(string auth, string? serviceUrl) {
    ModelProvider|ai:Error provider = serviceUrl is string ? new (auth, COMMAND_A_03_2025, serviceUrl = serviceUrl) : new (auth, COMMAND_A_03_2025);
    if provider !is ai:Error {
        test:assertFail("expected an ai:Error for a blank API key with the Cohere API URL");
    }
    test:assertEquals(provider.message(), "'apiKey' must not be empty when using the Cohere API service URL.");
}

@test:Config
function testChatBlankAuthWithCustomUrlSendsNoAuthorization() returns error? {
    clearCapturedRequests(NO_AUTH_MARKER);
    ModelProvider provider = check new ("", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    CapturedRequest[] captured = getCapturedRequests(NO_AUTH_MARKER);
    test:assertEquals(captured.length(), 1);
    test:assertFalse(captured[0].headers.hasKey("authorization"));
    clearCapturedRequests(NO_AUTH_MARKER);
}

@test:Config
function testChatAuthSentAsBearerToken() returns error? {
    string marker = "test-api-key-chat-auth";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].headers["authorization"], "Bearer test-api-key-chat-auth");
}

@test:Config {
    dataProvider: chatServiceUrlPaths
}
function testChatServiceUrlRequestPath(string serviceUrl, string expectedPath) returns error? {
    string marker = "test-api-key-chat-url-" + serviceUrl;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = serviceUrl);
    _ = check provider->chat([{role: ai:USER, content: "hi"}]);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].path, expectedPath);
}

function chatServiceUrlPaths() returns map<[string, string]> => {
    "custom": [MOCK_SERVICE_URL, "/v2/chat"],
    "trailing slash": [MOCK_SERVICE_URL + "/", "/v2/chat"],
    "path prefix": [MOCK_SERVICE_URL + "/cohere", "/cohere/v2/chat"],
    "path prefix with trailing slash": [MOCK_SERVICE_URL + "/cohere/", "/cohere/v2/chat"]
};

@test:Config {
    dataProvider: invalidServiceUrls
}
function testChatInvalidServiceUrlFailsAtInit(string serviceUrl) {
    ModelProvider|ai:Error provider = new ("test-api-key", COMMAND_A_03_2025, serviceUrl = serviceUrl);
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for serviceUrl '${serviceUrl}'`);
    }
    test:assertTrue(provider.message().startsWith("Invalid 'serviceUrl'"), provider.message());
}

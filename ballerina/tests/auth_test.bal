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
function testAuthSentAsBearerToken() returns error? {
    string marker = "test-api-key-auth";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->embed(<ai:TextChunk>{content: "hello"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].headers["authorization"], "Bearer test-api-key-auth");
}

@test:Config {
    dataProvider: blankAuthWithCohereUrl
}
function testBlankAuthWithCohereUrlFailsAtInit(string auth, string? serviceUrl) {
    EmbeddingProvider|ai:Error provider = serviceUrl is string ? new (auth, EMBED_V5_0_PRO, serviceUrl = serviceUrl) : new (auth, EMBED_V5_0_PRO);
    if provider !is ai:Error {
        test:assertFail("expected an ai:Error for a blank API key with the Cohere API URL");
    }
    test:assertEquals(provider.message(), "'apiKey' must not be empty when using the Cohere API service URL.");
}

function blankAuthWithCohereUrl() returns map<[string, string?]> => {
    "empty, default url": ["", ()],
    "whitespace, default url": ["  ", ()],
    "empty, default url with trailing slash": ["", "https://api.cohere.com/"]
};

@test:Config
function testBlankAuthWithCustomUrlSendsNoAuthorization() returns error? {
    clearCapturedRequests(NO_AUTH_MARKER);
    EmbeddingProvider provider = check new ("", EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->embed(<ai:TextChunk>{content: "hello"});
    CapturedRequest[] captured = getCapturedRequests(NO_AUTH_MARKER);
    test:assertEquals(captured.length(), 1);
    test:assertFalse(captured[0].headers.hasKey("authorization"));
    clearCapturedRequests(NO_AUTH_MARKER);
}

@test:Config {
    dataProvider: errorTriggers
}
function testErrorsDoNotLeakAuth(string trigger) returns error? {
    string auth = "test-api-key-secret-value";
    EmbeddingProvider provider = check new (auth, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: trigger});
    if result !is ai:Error {
        test:assertFail("expected an ai:Error");
    }
    test:assertFalse(result.message().includes(auth), result.message());
    test:assertFalse(result.detail().toString().includes(auth));
    test:assertFalse(result.toString().includes(auth), result.toString());
    error? cause = result.cause();
    if cause is error {
        test:assertFalse(cause.toString().includes(auth));
    }
}

function errorTriggers() returns map<[string]> => {
    "401": ["STATUS_401"],
    "malformed non-JSON": ["MALFORMED_NON_JSON"],
    "malformed empty": ["MALFORMED_EMPTY"]
};

// The key is the `apiKey` parameter, as in the other ballerinax/ai.* providers, so it can be passed by name.
@test:Config
function testApiKeyAsNamedArgument() returns error? {
    string marker = "test-api-key-named-argument";
    clearCapturedRequests(marker);
    ModelProvider model = check new (apiKey = marker, modelType = COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check model->chat({role: "user", content: "TEXT:hi"});
    EmbeddingProvider embeddings = check new (apiKey = marker, modelType = EMBED_V4_0, serviceUrl = MOCK_SERVICE_URL);
    _ = check embeddings->embed(<ai:TextChunk>{content: "hi"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 2);
    foreach CapturedRequest request in captured {
        test:assertEquals(request.headers["authorization"], string `Bearer ${marker}`);
    }
}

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

const ERROR_BODY = "{\"id\":\"x\",\"message\":\"invalid request\"}";

@test:Config {
    dataProvider: statusClasses
}
function testHttpErrorClass(int statusCode, boolean isConnectionError) {
    ai:LlmError err = toHttpError(statusCode, ERROR_BODY, MOCK_SERVICE_URL);
    test:assertEquals(err is ai:LlmConnectionError, isConnectionError);
    test:assertTrue(err !is ai:LlmInvalidResponseError);
    test:assertTrue(err.message().startsWith(
            string `Cohere API request failed with status ${statusCode}: invalid request`), err.message());
    test:assertEquals(err.detail(), <HttpErrorDetail>{statusCode, body: ERROR_BODY});
}

function statusClasses() returns map<[int, boolean]> => {
    "400": [400, false],
    "401": [401, false],
    "402": [402, false],
    "403": [403, false],
    "404": [404, false],
    "418": [418, false],
    "422": [422, false],
    "429": [429, true],
    "498": [498, false],
    "499": [499, true],
    "500": [500, true],
    "501": [501, false],
    "502": [502, true],
    "503": [503, true],
    "504": [504, true]
};

@test:Config {
    dataProvider: errorBodies
}
function testHttpErrorMessage(string body, string expectedDetail) {
    ai:LlmError err = toHttpError(400, body, MOCK_SERVICE_URL);
    test:assertEquals(err.message(), "Cohere API request failed with status 400: " + expectedDetail);
    test:assertEquals(err.detail(), <HttpErrorDetail>{statusCode: 400, body});
}

function errorBodies() returns map<[string, string]> {
    string longText = repeatText("y", 700);
    return {
        "message": [ERROR_BODY, "invalid request"],
        "no message": ["{\"id\":\"x\"}", "{\"id\":\"x\"}"],
        "object message": ["{\"message\":{\"a\":1}}", "{\"message\":{\"a\":1}}"],
        "non-JSON": ["upstream gateway failure", "upstream gateway failure"],
        "long non-JSON truncated": [longText, longText.substring(0, 500)],
        "empty": ["", "no response body"],
        "whitespace": ["  ", "no response body"]
    };
}

@test:Config
function testUnauthorizedMessageNamesServiceUrl() {
    ai:LlmError err = toHttpError(401, ERROR_BODY, MOCK_SERVICE_URL);
    test:assertEquals(err.message(),
            "Cohere API request failed with status 401: invalid request; check the API key for " + MOCK_SERVICE_URL);
}

@test:Config {
    dataProvider: providerStatuses
}
function testEmbedMapsStatusErrors(string trigger, int statusCode, boolean isConnectionError) returns error? {
    string marker = "test-api-key-err-core-" + trigger;
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: trigger});
    if result !is ai:LlmError {
        test:assertFail("expected an ai:LlmError");
    }
    test:assertEquals(result is ai:LlmConnectionError, isConnectionError);
    test:assertEquals(result.message(),
            string `Cohere API request failed with status ${statusCode}: simulated ${statusCode}`);
    HttpErrorDetail detail = check result.detail().ensureType();
    test:assertEquals(detail.statusCode, statusCode);
    test:assertEquals(check detail.body.fromJsonString(), {id: "x", message: string `simulated ${statusCode}`});
}

function providerStatuses() returns map<[string, int, boolean]> => {
    "400": ["STATUS_400", 400, false],
    "500": ["STATUS_500", 500, true]
};

@test:Config
function testEmbedConnectionRefused() returns error? {
    EmbeddingProvider provider = check new ("test-api-key-err-refused", EMBED_V5_0_PRO, serviceUrl = "http://localhost:9399");
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: "hello"});
    if result !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError");
    }
    test:assertTrue(result.message().startsWith("Failed to reach the Cohere API at 'http://localhost:9399'"),
            result.message());
}

@test:Config
function testEmbedTimeout() returns error? {
    EmbeddingProvider provider = check new ("test-api-key-err-timeout", EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, timeout = 1);
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: "SLOW"});
    if result !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError");
    }
    test:assertTrue(result.message().startsWith("Failed to reach the Cohere API"), result.message());
}

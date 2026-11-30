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
import ballerina/http;
import ballerina/test;

const STATUS_MESSAGE = "invalid request: bad";

// Sends the trigger through embed, batchEmbed and chat and returns the error of each call, keyed by operation.
function statusErrors(string marker, string trigger, string serviceUrl = MOCK_SERVICE_URL)
        returns map<ai:LlmError>|error {
    EmbeddingProvider embedProvider = check new (marker, EMBED_V5_0_PRO, serviceUrl = serviceUrl);
    ModelProvider chatProvider = check new (marker, COMMAND_A_03_2025, serviceUrl = serviceUrl);
    ai:Embedding|ai:Error embedResult = embedProvider->embed(<ai:TextChunk>{content: trigger});
    ai:Embedding[]|ai:Error batchResult = embedProvider->batchEmbed([<ai:TextChunk>{content: trigger}]);
    ai:ChatAssistantMessage|ai:Error chatResult = chatProvider->chat([{role: ai:USER, content: trigger}]);
    map<ai:Embedding|ai:Embedding[]|ai:ChatAssistantMessage|ai:Error> results = {
        embed: embedResult,
        batchEmbed: batchResult,
        chat: chatResult
    };
    map<ai:LlmError> errors = {};
    foreach [string, ai:Embedding|ai:Embedding[]|ai:ChatAssistantMessage|ai:Error] [operation, result]
            in results.entries() {
        if result !is ai:LlmError {
            return error(string `expected an ai:LlmError from ${operation}`);
        }
        errors[operation] = result;
    }
    return errors;
}

// Checks the class, message and detail of a status error returned with the mock's {"id", "message"} body.
function assertStatusError(string operation, ai:LlmError err, int statusCode, boolean isConnectionError,
        string expectedMessage) returns error? {
    test:assertEquals(err is ai:LlmConnectionError, isConnectionError, operation);
    test:assertTrue(err !is ai:LlmInvalidResponseError, operation);
    test:assertEquals(err.message(), expectedMessage, operation);
    HttpErrorDetail detail = check err.detail().ensureType();
    test:assertEquals(detail.statusCode, statusCode, operation);
    test:assertEquals(check detail.body.fromJsonString(), {id: "x", message: STATUS_MESSAGE}, operation);
}

@test:Config
function testStatus400() returns error? {
    string marker = "test-api-key-status-400";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_400:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 400, false,
                "Cohere API request failed with status 400: invalid request: bad");
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertEquals(detail.body, {id: "x", message: STATUS_MESSAGE}.toJsonString(), operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus401() returns error? {
    string marker = "test-api-key-status-401-secret";
    string serviceUrl = "http://127.0.0.1:9090";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_401:" + STATUS_MESSAGE, serviceUrl + "/");
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 401, false,
                "Cohere API request failed with status 401: invalid request: bad; check the API key for "
                + serviceUrl);
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertFalse(err.message().includes(marker), operation);
        test:assertFalse(detail.body.includes(marker), operation);
        test:assertFalse(err.detail().toString().includes(marker), operation);
    }
}

@test:Config
function testStatus402() returns error? {
    map<ai:LlmError> errors = check statusErrors("test-api-key-status-402", "STATUS_402:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 402, false,
                "Cohere API request failed with status 402: invalid request: bad");
    }
}

@test:Config
function testStatus403() returns error? {
    string marker = "test-api-key-status-403";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_403:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 403, false,
                "Cohere API request failed with status 403: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus404() returns error? {
    string marker = "test-api-key-status-404";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_404:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 404, false,
                "Cohere API request failed with status 404: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus422() returns error? {
    string marker = "test-api-key-status-422";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_422:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 422, false,
                "Cohere API request failed with status 422: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus429() returns error? {
    string marker = "test-api-key-status-429";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_429:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 429, true,
                "Cohere API request failed with status 429: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus429RetriedThenSucceeds() returns error? {
    http:RetryConfig retryConfig = {count: 1, interval: 0.1, statusCodes: [429]};
    string embedMarker = "test-api-key-status-429-retry-embed";
    string batchMarker = "test-api-key-status-429-retry-batch";
    string chatMarker = "test-api-key-status-429-retry-chat";
    clearCapturedRequests(embedMarker);
    clearCapturedRequests(batchMarker);
    clearCapturedRequests(chatMarker);

    EmbeddingProvider embedProvider = check new (embedMarker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL,
        retryConfig = retryConfig
    );
    ai:Embedding embedding = check embedProvider->embed(<ai:TextChunk>{content: "FAIL_THEN_OK_1_429"});
    test:assertEquals(embedding, mockVector(1, 0));
    test:assertEquals(getCapturedRequests(embedMarker).length(), 2);

    EmbeddingProvider batchProvider = check new (batchMarker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL,
        retryConfig = retryConfig
    );
    ai:Embedding[] embeddings = check batchProvider->batchEmbed([<ai:TextChunk>{content: "FAIL_THEN_OK_1_429"}]);
    test:assertEquals(embeddings, [mockVector(1, 0)]);
    test:assertEquals(getCapturedRequests(batchMarker).length(), 2);

    ModelProvider chatProvider = check new (chatMarker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, retryConfig = retryConfig);
    ai:ChatAssistantMessage message = check chatProvider->chat([{role: ai:USER, content: "FAIL_THEN_OK_1_429"}]);
    test:assertEquals(message.role, ai:ASSISTANT);
    test:assertEquals(getCapturedRequests(chatMarker).length(), 2);
}

@test:Config
function testStatus498() returns error? {
    string marker = "test-api-key-status-498";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_498:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 498, false,
                "Cohere API request failed with status 498: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus499() returns error? {
    string marker = "test-api-key-status-499";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_499:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 499, true,
                "Cohere API request failed with status 499: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus500() returns error? {
    string marker = "test-api-key-status-500";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_500:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 500, true,
                "Cohere API request failed with status 500: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus500EmptyBody() returns error? {
    string marker = "test-api-key-status-500-empty";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_500_EMPTY");
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        test:assertTrue(err is ai:LlmConnectionError, operation);
        test:assertEquals(err.message(), "Cohere API request failed with status 500: no response body", operation);
        test:assertTrue(err.message().endsWith("no response body"), operation);
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertEquals(detail.statusCode, 500, operation);
        test:assertEquals(detail.body, "", operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus501() returns error? {
    string marker = "test-api-key-status-501";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_501:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 501, false,
                "Cohere API request failed with status 501: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus503() returns error? {
    string marker = "test-api-key-status-503";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_503:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 503, true,
                "Cohere API request failed with status 503: invalid request: bad");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus503TextBody() returns error? {
    string marker = "test-api-key-status-503-text";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_503_TEXT");
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        test:assertTrue(err is ai:LlmConnectionError, operation);
        test:assertEquals(err.message(), "Cohere API request failed with status 503: plain text failure 503",
                operation);
        test:assertTrue(err.message().includes("plain text failure 503"), operation);
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertEquals(detail.statusCode, 503, operation);
        test:assertEquals(detail.body, "plain text failure 503", operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatus504() returns error? {
    string marker = "test-api-key-status-504";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_504:" + STATUS_MESSAGE);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, 504, true,
                "Cohere API request failed with status 504: invalid request: bad");
        test:assertTrue(err.message().includes("504"), operation);
        test:assertTrue(err.message().includes(STATUS_MESSAGE), operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

function undocumentedStatusData() returns [int, boolean][] => [
    [502, true],
    [405, false],
    [418, false]
];

@test:Config {dataProvider: undocumentedStatusData}
function testUndocumentedStatus(int statusCode, boolean isConnectionError) returns error? {
    string marker = string `test-api-key-status-${statusCode}`;
    map<ai:LlmError> errors = check statusErrors(marker, string `STATUS_${statusCode}:${STATUS_MESSAGE}`);
    test:assertEquals(errors.length(), 3);
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        check assertStatusError(operation, err, statusCode, isConnectionError,
                string `Cohere API request failed with status ${statusCode}: invalid request: bad`);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatusBodyWithoutMessage() returns error? {
    string marker = "test-api-key-status-400-no-message";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_400_NO_MESSAGE");
    string body = {id: "x"}.toJsonString();
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        test:assertFalse(err is ai:LlmConnectionError, operation);
        test:assertEquals(err.message(), "Cohere API request failed with status 400: " + body, operation);
        test:assertTrue(err.message().includes(body), operation);
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertEquals(detail.statusCode, 400, operation);
        test:assertEquals(detail.body, body, operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatusLongHtmlBodyTruncated() returns error? {
    string marker = "test-api-key-status-502-html";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_502_HTML");
    string body = "<html><body>" + repeatText("x", 600) + "</body></html>";
    string prefix = "Cohere API request failed with status 502: ";
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        test:assertTrue(err is ai:LlmConnectionError, operation);
        test:assertEquals(err.message(), prefix + body.substring(0, 500), operation);
        test:assertEquals(err.message().length() - prefix.length(), 500, operation);
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertEquals(detail.statusCode, 502, operation);
        test:assertEquals(detail.body, body, operation);
        test:assertTrue(detail.body.length() > 500, operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testStatusNonStringMessage() returns error? {
    string marker = "test-api-key-status-400-object-message";
    map<ai:LlmError> errors = check statusErrors(marker, "STATUS_400_OBJECT_MESSAGE");
    string body = {message: {a: 1}}.toJsonString();
    foreach [string, ai:LlmError] [operation, err] in errors.entries() {
        test:assertFalse(err is ai:LlmConnectionError, operation);
        test:assertTrue(err !is ai:LlmInvalidResponseError, operation);
        test:assertEquals(err.message(), "Cohere API request failed with status 400: " + body, operation);
        HttpErrorDetail detail = check err.detail().ensureType();
        test:assertEquals(detail.statusCode, 400, operation);
        test:assertEquals(detail.body, body, operation);
    }
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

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

const UNUSED_PORT = 9398;

@test:Config
function testRetryConfigRetriesTransientStatus() returns error? {
    string marker = "test-api-key-cfg-retry";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL,
        retryConfig = {count: 2, interval: 0.1, statusCodes: [503]}
    );
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "FAIL_THEN_OK_2_503"});
    test:assertEquals(embedding, mockVector(2, 0));
    test:assertEquals(getCapturedRequests(marker).length(), 3);
}

@test:Config
function testWithoutRetryConfigTransientStatusFails() returns error? {
    string marker = "test-api-key-cfg-no-retry";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: "FAIL_THEN_OK_2_503"});
    test:assertTrue(result is ai:LlmConnectionError);
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

@test:Config {
    dataProvider: httpVersions
}
function testHttpVersionSucceeds(http:HttpVersion httpVersion) returns error? {
    string marker = "test-api-key-cfg-version-" + httpVersion;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, httpVersion = httpVersion);
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "hello"});
    test:assertEquals(embedding, mockVector(0, 0));
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

function httpVersions() returns map<[http:HttpVersion]> => {
    "HTTP_1_1": [http:HTTP_1_1],
    "HTTP_2_0": [http:HTTP_2_0]
};

@test:Config {
    dataProvider: compressionModes
}
function testCompressionSucceeds(http:Compression compression) returns error? {
    string marker = "test-api-key-cfg-compression-" + compression;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, compression = compression);
    ai:Embedding[] embeddings = check provider->batchEmbed([<ai:TextChunk>{content: "a"}, <ai:TextChunk>{content: "b"}]);
    test:assertEquals(embeddings, [mockVector(0, 0), mockVector(0, 1)]);
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

function compressionModes() returns map<[http:Compression]> => {
    "never": [http:COMPRESSION_NEVER],
    "always": [http:COMPRESSION_ALWAYS]
};

@test:Config
function testForwardedHeaderEnabled() returns error? {
    string marker = "test-api-key-cfg-forwarded";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, forwarded = "enable");
    _ = check provider->embed(<ai:TextChunk>{content: "hello"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertTrue(captured[0].headers.hasKey("forwarded"), captured[0].headers.toString());
}

@test:Config
function testForwardedHeaderDisabledByDefault() returns error? {
    string marker = "test-api-key-cfg-forwarded-default";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->embed(<ai:TextChunk>{content: "hello"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertFalse(captured[0].headers.hasKey("forwarded"), captured[0].headers.toString());
}

@test:Config
function testResponseLimitsReturnError() returns error? {
    EmbeddingProvider provider = check new ("test-api-key-cfg-limits", EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL,
        responseLimits = {maxEntityBodySize: 10}
    );
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: "hello"});
    test:assertTrue(result is ai:Error, "expected an ai:Error when the response exceeds the size limit");
}

@test:Config
function testSecureSocketWithMissingCertReturnsError() {
    EmbeddingProvider|ai:Error provider = new ("test-api-key-cfg-tls", EMBED_V5_0_PRO, serviceUrl = "https://localhost:9443",
        secureSocket = {cert: "tests/resources/missing-cert.pem"}
    );
    if provider is ai:Error {
        return;
    }
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: "hello"});
    test:assertTrue(result is ai:Error, "expected an ai:Error at init or on the call");
}

@test:Config
function testUnreachableProxyReturnsConnectionError() returns error? {
    EmbeddingProvider provider = check new ("test-api-key-cfg-proxy", EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL,
        httpVersion = http:HTTP_1_1, proxy = {host: "localhost", port: UNUSED_PORT}
    );
    ai:Embedding|ai:Error result = provider->embed(<ai:TextChunk>{content: "hello"});
    if result !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError");
    }
    test:assertTrue(result.message().startsWith("Failed to reach the Cohere API"), result.message());
}

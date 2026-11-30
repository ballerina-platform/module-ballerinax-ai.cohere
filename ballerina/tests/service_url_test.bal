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
function testDefaultServiceUrl() {
    test:assertEquals(DEFAULT_COHERE_SERVICE_URL, "https://api.cohere.com");
    test:assertEquals(validateConnection(DEFAULT_COHERE_SERVICE_URL, "test-api-key"), "https://api.cohere.com");
    // A blank API key is rejected only for the Cohere API URL, so this shows the init default is that URL.
    EmbeddingProvider|ai:Error provider = new ("", EMBED_V5_0_PRO);
    test:assertTrue(provider is ai:Error);
}

@test:Config {
    dataProvider: serviceUrlPaths
}
function testServiceUrlRequestPath(string serviceUrl, string expectedPath) returns error? {
    string marker = "test-api-key-url-" + serviceUrl;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = serviceUrl);
    _ = check provider->embed(<ai:TextChunk>{content: "hello"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].path, expectedPath);
}

function serviceUrlPaths() returns map<[string, string]> => {
    "custom": [MOCK_SERVICE_URL, "/v2/embed"],
    "trailing slash": [MOCK_SERVICE_URL + "/", "/v2/embed"],
    "path prefix": [MOCK_SERVICE_URL + "/cohere", "/cohere/v2/embed"],
    "path prefix with trailing slash": [MOCK_SERVICE_URL + "/cohere/", "/cohere/v2/embed"]
};

@test:Config {
    dataProvider: invalidServiceUrls
}
function testInvalidServiceUrlFailsAtInit(string serviceUrl) {
    EmbeddingProvider|ai:Error provider = new ("test-api-key", EMBED_V5_0_PRO, serviceUrl = serviceUrl);
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for serviceUrl '${serviceUrl}'`);
    }
    test:assertTrue(provider.message().startsWith("Invalid 'serviceUrl'"), provider.message());
}

function invalidServiceUrls() returns map<[string]> => {
    "empty": [""],
    "not a url": ["not a url"],
    "ftp scheme": ["ftp://host"],
    "no host": ["http://"],
    "slash only": ["/"],
    "space in host": ["http://local host:9090"]
};

@test:Config {
    dataProvider: validServiceUrls
}
function testValidServiceUrlNormalisation(string serviceUrl, string expected) {
    test:assertEquals(validateConnection(serviceUrl, "test-api-key"), expected);
}

function validServiceUrls() returns map<[string, string]> => {
    "https": ["https://cohere.example.com", "https://cohere.example.com"],
    "upper-case scheme": ["HTTPS://cohere.example.com/", "HTTPS://cohere.example.com"],
    "ipv4 with port": ["http://10.0.0.5:8080/", "http://10.0.0.5:8080"],
    "ipv6": ["http://[::1]:9090", "http://[::1]:9090"],
    "path prefix": ["https://gateway.example.com/cohere", "https://gateway.example.com/cohere"]
};

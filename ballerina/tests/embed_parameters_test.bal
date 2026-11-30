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
function testOutputDimensionUnset() returns error? {
    string marker = "test-api-key-output-dimension-unset";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->embed(<ai:TextChunk>{content: "a"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    map<json> body = check captured[0].body.ensureType();
    test:assertFalse(body.hasKey("output_dimension"));
}

@test:Config {
    dataProvider: validOutputDimensions
}
function testValidOutputDimension(string model, int dimension) returns error? {
    string marker = string `test-api-key-output-dimension-${model}-${dimension}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, model, MOCK_SERVICE_URL, outputDimension = dimension);
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "a"});
    float[] vector = check embedding.ensureType();
    test:assertEquals(vector.length(), dimension);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.output_dimension, dimension);
    test:assertEquals(check captured[0].body.model, model);
}

function validOutputDimensions() returns map<[string, int]>|error {
    map<[string, int]> cases = {};
    foreach string model in [EMBED_V5_0_PRO, EMBED_V5_0_FAST] {
        foreach int dimension in [256, 512, 768, 1024, 1536, 2048] {
            cases[string `${model} ${dimension}`] = [model, dimension];
        }
    }
    foreach int dimension in [256, 512, 1024, 1536] {
        cases[string `${EMBED_V4_0} ${dimension}`] = [EMBED_V4_0, dimension];
    }
    cases["custom 1"] = ["my-custom-embed-model", 1];
    cases["custom 300"] = ["my-custom-embed-model", 300];
    return cases;
}

@test:Config {
    dataProvider: invalidOutputDimensions
}
function testInvalidOutputDimension(string model, int dimension) returns error? {
    string marker = string `test-api-key-invalid-output-dimension-${model}-${dimension}`;
    clearCapturedRequests(marker);
    EmbeddingProvider|ai:Error provider = new (marker, model, MOCK_SERVICE_URL, outputDimension = dimension);
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for outputDimension ${dimension} on ${model}`);
    }
    test:assertTrue(provider.message().includes("outputDimension"), provider.message());
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function invalidOutputDimensions() returns map<[string, int]>|error {
    map<[string, int]> cases = {};
    foreach string model in [EMBED_V5_0_PRO, EMBED_V5_0_FAST] {
        foreach int dimension in [0, -1, 100, 4096] {
            cases[string `${model} ${dimension}`] = [model, dimension];
        }
    }
    foreach int dimension in [768, 2048, 0] {
        cases[string `${EMBED_V4_0} ${dimension}`] = [EMBED_V4_0, dimension];
    }
    foreach string model in [
        EMBED_ENGLISH_V3_0,
        EMBED_MULTILINGUAL_V3_0,
        EMBED_ENGLISH_LIGHT_V3_0,
        EMBED_MULTILINGUAL_LIGHT_V3_0
    ] {
        cases[string `${model} 1024`] = [model, 1024];
    }
    cases["custom 0"] = ["my-custom-embed-model", 0];
    cases["custom -1"] = ["my-custom-embed-model", -1];
    return cases;
}

@test:Config
function testTruncateDefault() returns error? {
    string marker = "test-api-key-truncate-default";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->embed(<ai:TextChunk>{content: "a"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.truncate, "END");
}

@test:Config {
    dataProvider: truncateCases
}
function testTruncate(TruncateMode truncate, boolean batch) returns error? {
    string marker = string `test-api-key-truncate-${truncate}-${batch}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, truncate = truncate);
    if batch {
        _ = check provider->batchEmbed(<ai:TextChunk[]>[{content: "a"}, {content: "b"}]);
    } else {
        _ = check provider->embed(<ai:TextChunk>{content: "a"});
    }
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.truncate, truncate);
}

function truncateCases() returns map<[TruncateMode, boolean]> => {
    "NONE embed": [NONE, false],
    "NONE batchEmbed": [NONE, true],
    "START embed": [START, false],
    "START batchEmbed": [START, true],
    "END embed": [END, false],
    "END batchEmbed": [END, true]
};

@test:Config
function testMaxTokensUnset() returns error? {
    string marker = "test-api-key-max-tokens-unset";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->batchEmbed(<ai:TextChunk[]>[{content: "a"}]);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    map<json> body = check captured[0].body.ensureType();
    test:assertFalse(body.hasKey("max_tokens"));
}

@test:Config {
    dataProvider: validMaxTokens
}
function testValidMaxTokens(int maxTokens) returns error? {
    string marker = string `test-api-key-max-tokens-${maxTokens}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, maxTokens = maxTokens);
    _ = check provider->embed(<ai:TextChunk>{content: "a"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.max_tokens, maxTokens);
}

function validMaxTokens() returns map<[int]> => {
    "1": [1],
    "512": [512],
    "128000": [128000]
};

@test:Config {
    dataProvider: invalidMaxTokens
}
function testInvalidMaxTokens(int maxTokens) {
    string marker = string `test-api-key-invalid-max-tokens-${maxTokens}`;
    clearCapturedRequests(marker);
    EmbeddingProvider|ai:Error provider = new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, maxTokens = maxTokens);
    if provider !is ai:Error {
        test:assertFail(string `expected an ai:Error for maxTokens ${maxTokens}`);
    }
    test:assertTrue(provider.message().includes("maxTokens"), provider.message());
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function invalidMaxTokens() returns map<[int]> => {
    "0": [0],
    "-1": [-1]
};

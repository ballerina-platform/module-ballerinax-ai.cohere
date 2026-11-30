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
function testEmbeddingProviderAsAiEmbeddingProvider() returns error? {
    string marker = "test-api-key-emb-contract";
    clearCapturedRequests(marker);
    ai:EmbeddingProvider provider = check new EmbeddingProvider(marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "hello"});
    test:assertEquals(embedding, mockVector(0, 0));
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

@test:Config
function testEmbedDefaultRequest() returns error? {
    string marker = "test-api-key-emb-default";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "hello"});
    test:assertEquals(embedding, mockVector(0, 0));

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].path, "/v2/embed");
    test:assertEquals(captured[0].headers["authorization"], "Bearer " + marker);
    string contentType = captured[0].headers["content-type"] ?: "";
    test:assertTrue(contentType.startsWith("application/json"), contentType);
    json expected = {
        model: "embed-v5.0-pro",
        texts: ["hello"],
        input_type: "search_query",
        embedding_types: ["float"],
        truncate: "END"
    };
    test:assertEquals(captured[0].body, expected);
}

@test:Config {
    dataProvider: embeddingModelNames
}
function testEmbedSendsModelName(string modelType) returns error? {
    string marker = "test-api-key-emb-model-" + modelType;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, modelType, MOCK_SERVICE_URL);
    _ = check provider->embed(<ai:TextChunk>{content: "hello"});
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.model, modelType);
}

function embeddingModelNames() returns map<[string]> => {
    "embed-v5.0-pro": [EMBED_V5_0_PRO],
    "embed-v5.0-fast": [EMBED_V5_0_FAST],
    "embed-v4.0": [EMBED_V4_0],
    "embed-english-v3.0": [EMBED_ENGLISH_V3_0],
    "embed-multilingual-v3.0": [EMBED_MULTILINGUAL_V3_0],
    "embed-english-light-v3.0": [EMBED_ENGLISH_LIGHT_V3_0],
    "embed-multilingual-light-v3.0": [EMBED_MULTILINGUAL_LIGHT_V3_0],
    "custom": ["embed-custom-x"]
};

@test:Config
function testEmbeddingModelNamesEnum() {
    COHERE_EMBEDDING_MODEL_NAMES[] names = [
        EMBED_V5_0_PRO,
        EMBED_V5_0_FAST,
        EMBED_V4_0,
        EMBED_ENGLISH_V3_0,
        EMBED_MULTILINGUAL_V3_0,
        EMBED_ENGLISH_LIGHT_V3_0,
        EMBED_MULTILINGUAL_LIGHT_V3_0
    ];
    string[] expected = [
        "embed-v5.0-pro",
        "embed-v5.0-fast",
        "embed-v4.0",
        "embed-english-v3.0",
        "embed-multilingual-v3.0",
        "embed-english-light-v3.0",
        "embed-multilingual-light-v3.0"
    ];
    test:assertEquals(names, expected);
}

@test:Config {
    dataProvider: blankModelTypes
}
function testEmbeddingProviderRejectsBlankModelType(string modelType) {
    string marker = "test-api-key-emb-blank-model";
    clearCapturedRequests(marker);
    EmbeddingProvider|ai:Error provider = new (marker, modelType, MOCK_SERVICE_URL);
    if provider !is ai:Error {
        test:assertFail("expected an ai:Error for a blank modelType");
    }
    test:assertEquals(provider.message(), "'modelType' must not be empty.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function blankModelTypes() returns map<[string]> => {
    "empty": [""],
    "whitespace": ["   "]
};

@test:Config
function testEmbedTextDocument() returns error? {
    string marker = "test-api-key-emb-text-document";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding embedding = check provider->embed(<ai:TextDocument>{content: "a text document"});
    test:assertEquals(embedding, mockVector(0, 0));
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.texts, ["a text document"]);
}

@test:Config {
    dataProvider: unsupportedChunks
}
function testEmbedRejectsUnsupportedChunk(ai:Chunk chunk) returns error? {
    string marker = "test-api-key-emb-unsupported";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding|ai:Error embedding = provider->embed(chunk);
    if embedding !is ai:Error {
        test:assertFail("expected an ai:Error for an unsupported chunk");
    }
    test:assertEquals(embedding.message(),
            "Unsupported chunk type. Expected elements of type 'ai:TextChunk|ai:TextDocument'.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function unsupportedChunks() returns map<[ai:Chunk]> => {
    "image": [<ai:ImageDocument>{content: "https://example.com/cat.png"}],
    "audio": [<ai:AudioDocument>{content: [1, 2, 3]}],
    "file": [<ai:FileDocument>{content: {fileId: "file-1"}}],
    "binary": [<ai:BinaryDocument>{content: [4, 5, 6]}]
};

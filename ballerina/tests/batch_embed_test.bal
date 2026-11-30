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
function testBatchEmbedPreservesOrder() returns error? {
    string marker = "test-api-key-batch-order";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:TextChunk[] chunks = [{content: "first"}, {content: "second"}, {content: "third"}];
    ai:Embedding[] embeddings = check provider->batchEmbed(chunks);
    test:assertEquals(embeddings, [mockVector(0, 0), mockVector(0, 1), mockVector(0, 2)]);

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].path, "/v2/embed");
    json expected = {
        model: "embed-v5.0-pro",
        texts: ["first", "second", "third"],
        input_type: "search_document",
        embedding_types: ["float"],
        truncate: "END"
    };
    test:assertEquals(captured[0].body, expected);
}

@test:Config
function testBatchEmbedEmptyInput() returns error? {
    string marker = "test-api-key-batch-empty";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding[] embeddings = check provider->batchEmbed([]);
    test:assertEquals(embeddings, []);
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

@test:Config
function testBatchEmbedMixedTextChunks() returns error? {
    string marker = "test-api-key-batch-mixed";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Chunk[] chunks = [
        <ai:TextChunk>{content: "chunk one"},
        <ai:TextDocument>{content: "document two"},
        <ai:TextChunk>{content: "chunk three"}
    ];
    ai:Embedding[] embeddings = check provider->batchEmbed(chunks);
    test:assertEquals(embeddings.length(), 3);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.texts, ["chunk one", "document two", "chunk three"]);
}

@test:Config
function testBatchEmbedRejectsUnsupportedChunk() returns error? {
    string marker = "test-api-key-batch-unsupported";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Chunk[] chunks = [
        <ai:TextChunk>{content: "text"},
        <ai:ImageDocument>{content: "https://example.com/cat.png"}
    ];
    ai:Embedding[]|ai:Error embeddings = provider->batchEmbed(chunks);
    if embeddings !is ai:Error {
        test:assertFail("expected an ai:Error for an unsupported chunk");
    }
    test:assertEquals(embeddings.message(),
            "Unsupported chunk type. Expected elements of type 'ai:TextChunk|ai:TextDocument'.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

@test:Config
function testBatchEmbedSingleChunk() returns error? {
    string marker = "test-api-key-batch-single";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding[] embeddings = check provider->batchEmbed([<ai:TextChunk>{content: "only"}]);
    test:assertEquals(embeddings, [mockVector(0, 0)]);
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

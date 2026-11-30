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

@test:Config {
    dataProvider: inputTypeCases
}
function testInputType(InputType? inputType, boolean batch, string expected) returns error? {
    string marker = string `test-api-key-input-type-${inputType ?: "unset"}-${batch}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, inputType = inputType);
    if batch {
        _ = check provider->batchEmbed(<ai:TextChunk[]>[{content: "a"}, {content: "b"}]);
    } else {
        _ = check provider->embed(<ai:TextChunk>{content: "a"});
    }
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.input_type, expected);
}

function inputTypeCases() returns map<[InputType?, boolean, string]> => {
    "unset embed": [(), false, "search_query"],
    "unset batchEmbed": [(), true, "search_document"],
    "search_document embed": [SEARCH_DOCUMENT, false, "search_document"],
    "search_document batchEmbed": [SEARCH_DOCUMENT, true, "search_document"],
    "search_query embed": [SEARCH_QUERY, false, "search_query"],
    "search_query batchEmbed": [SEARCH_QUERY, true, "search_query"],
    "classification embed": [CLASSIFICATION, false, "classification"],
    "classification batchEmbed": [CLASSIFICATION, true, "classification"],
    "clustering embed": [CLUSTERING, false, "clustering"],
    "clustering batchEmbed": [CLUSTERING, true, "clustering"]
};

@test:Config
function testInputTypeMembers() {
    string[] members = ["search_document", "search_query", "classification", "clustering"];
    foreach string member in members {
        test:assertTrue(member is InputType, member);
    }
    test:assertEquals([SEARCH_DOCUMENT, SEARCH_QUERY, CLASSIFICATION, CLUSTERING], members);
    string image = "image";
    test:assertFalse(image is InputType);
}

@test:Config
function testEmbeddingTypeDefault() returns error? {
    string marker = "test-api-key-embedding-type-default";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "a"});
    test:assertEquals(embedding, mockVector(0, 0));
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(check captured[0].body.embedding_types, ["float"]);
}

@test:Config {
    dataProvider: integerEmbeddingTypes
}
function testIntegerEmbeddingTypes(EmbeddingType embeddingType, int min, int max) returns error? {
    string marker = string `test-api-key-embedding-type-${embeddingType}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, embeddingType = embeddingType);
    ai:Embedding[] embeddings = check provider->batchEmbed(<ai:TextChunk[]>[{content: "a"}, {content: "b"}]);
    test:assertEquals(embeddings, [
                mockVector(0, 0, embeddingType = embeddingType),
                mockVector(0, 1, embeddingType = embeddingType)
            ]);
    float[] values = check embeddings[0].ensureType();
    test:assertEquals(values.slice(2), [<float>min, <float>max]);

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(check captured[0].body.embedding_types, [embeddingType]);
}

function integerEmbeddingTypes() returns map<[EmbeddingType, int, int]> => {
    "int8": [INT8, -128, 127],
    "uint8": [UINT8, 0, 255]
};

@test:Config {
    dataProvider: allEmbeddingTypes
}
function testEmbeddingTypeKeyMismatch(EmbeddingType embeddingType) returns error? {
    string marker = string `test-api-key-embedding-type-mismatch-${embeddingType}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, embeddingType = embeddingType);
    ai:Embedding|ai:Error embedding = provider->embed(<ai:TextChunk>{content: "WRONG_TYPE_KEY"});
    if embedding !is ai:LlmInvalidResponseError {
        test:assertFail("expected an ai:LlmInvalidResponseError for a missing embedding type key");
    }
    test:assertTrue(embedding.message().includes(embeddingType), embedding.message());
}

function allEmbeddingTypes() returns map<[EmbeddingType]> => {
    "float": [FLOAT],
    "int8": [INT8],
    "uint8": [UINT8]
};

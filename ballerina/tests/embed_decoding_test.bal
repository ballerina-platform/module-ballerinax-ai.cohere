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

const float[] DECODED_VECTOR = [1.0, 0.5, 0.001, -25.0];

@test:Config {
    dataProvider: decodeVariants
}
function testEmbedResponseDecoding(string variant) returns error? {
    string marker = string `test-api-key-decode-${variant}`;
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    string trigger = "DECODE_" + variant;

    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: trigger});
    test:assertEquals(embedding, DECODED_VECTOR);

    ai:Embedding[] embeddings = check provider->batchEmbed(<ai:TextChunk[]>[{content: trigger}, {content: "b"}]);
    test:assertEquals(embeddings, [DECODED_VECTOR, DECODED_VECTOR]);
}

function decodeVariants() returns map<[string]> => {
    "extra fields": ["EXTRA_FIELDS"],
    "no meta": ["NO_META"],
    "tokens int": ["TOKENS_INT"],
    "tokens decimal": ["TOKENS_DECIMAL"],
    "tokens exponent": ["TOKENS_EXPONENT"]
};

@test:Config {
    dataProvider: malformedEmbedVariants
}
function testMalformedEmbedResponse(string variant, string fragment, int batchSize) returns error? {
    string marker = string `test-api-key-malformed-embed-${variant}`;
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    string trigger = "MALFORMED_" + variant;

    ai:Embedding|ai:Error embedding = provider->embed(<ai:TextChunk>{content: trigger});
    if embedding !is ai:LlmInvalidResponseError {
        test:assertFail(string `expected an ai:LlmInvalidResponseError from embed for ${variant}`);
    }
    test:assertTrue(embedding.message().includes(fragment), embedding.message());

    ai:TextChunk[] chunks = [{content: trigger}];
    foreach int i in 1 ..< batchSize {
        chunks.push({content: string `text ${i}`});
    }
    ai:Embedding[]|ai:Error embeddings = provider->batchEmbed(chunks);
    if embeddings !is ai:LlmInvalidResponseError {
        test:assertFail(string `expected an ai:LlmInvalidResponseError from batchEmbed for ${variant}`);
    }
    string batchFragment = re `1 texts`.replace(fragment, string `${batchSize} texts`);
    test:assertTrue(embeddings.message().includes(batchFragment), embeddings.message());
}

function malformedEmbedVariants() returns map<[string, string, int]> => {
    "non-JSON body": ["NON_JSON", "not valid JSON", 2],
    "missing embeddings": ["NO_EMBEDDINGS", "no 'embeddings' object", 2],
    "embeddings not an object": ["EMBEDDINGS_NOT_OBJECT", "no 'embeddings' object", 2],
    "type key missing": ["TYPE_KEY_MISSING", "no 'float' embeddings", 2],
    "fewer vectors": ["FEWER_VECTORS", "0 embeddings for 1 texts", 2],
    "more vectors": ["MORE_VECTORS", "3 embeddings for 1 texts", 2],
    "non-numeric element": ["NON_NUMERIC", "non-numeric value", 1],
    "null vector": ["NULL_VECTOR", "not an array", 1]
};

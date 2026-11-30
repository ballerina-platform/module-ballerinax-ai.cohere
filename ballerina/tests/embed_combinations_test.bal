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

const CUSTOM_EMBED_MODEL = "my-custom-embed-model";
const INIT_ERROR = "init error";

@test:Config {
    dataProvider: smallEnumCombinations
}
function testSmallEnumCombination(InputType? inputType, EmbeddingType embeddingType, TruncateMode truncate)
        returns error? {
    string name = string `${inputType ?: "unset"}-${embeddingType}-${truncate}`;

    string marker = string `test-api-key-combination-${name}-embed`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, inputType = inputType,
        embeddingType = embeddingType, truncate = truncate
    );
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "a"});
    float[] vector = check embedding.ensureType();
    test:assertEquals(vector.length(), MOCK_DIMENSION);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].body, {
                                            model: EMBED_V5_0_PRO,
                                            texts: ["a"],
                                            input_type: inputType ?: SEARCH_QUERY,
                                            embedding_types: [embeddingType],
                                            truncate
                                        });

    marker = string `test-api-key-combination-${name}-batchEmbed`;
    clearCapturedRequests(marker);
    provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, inputType = inputType,
        embeddingType = embeddingType, truncate = truncate
    );
    ai:Embedding[] embeddings = check provider->batchEmbed(<ai:TextChunk[]>[{content: "a"}, {content: "b"}]);
    test:assertEquals(embeddings.length(), 2);
    foreach ai:Embedding item in embeddings {
        float[] values = check item.ensureType();
        test:assertEquals(values.length(), MOCK_DIMENSION);
    }
    captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].body, {
                                            model: EMBED_V5_0_PRO,
                                            texts: ["a", "b"],
                                            input_type: inputType ?: SEARCH_DOCUMENT,
                                            embedding_types: [embeddingType],
                                            truncate
                                        });
}

function smallEnumCombinations() returns map<[InputType?, EmbeddingType, TruncateMode]> {
    map<[InputType?, EmbeddingType, TruncateMode]> cases = {};
    InputType?[] inputTypes = [(), SEARCH_DOCUMENT, SEARCH_QUERY, CLASSIFICATION, CLUSTERING];
    EmbeddingType[] embeddingTypes = [FLOAT, INT8, UINT8];
    TruncateMode[] truncateModes = [NONE, START, END];
    foreach InputType? inputType in inputTypes {
        foreach EmbeddingType embeddingType in embeddingTypes {
            foreach TruncateMode truncate in truncateModes {
                cases[string `${inputType ?: "unset"} ${embeddingType} ${truncate}`] =
                    [inputType, embeddingType, truncate];
            }
        }
    }
    return cases;
}

@test:Config
function testSmallEnumCombinationCount() {
    test:assertEquals(smallEnumCombinations().length(), 45);
}

// One pairwise row: the init arguments and either the exact embed request body or INIT_ERROR.
type PairwiseRow record {|
    string model;
    int? dimension;
    EmbeddingType embeddingType;
    int? maxTokens;
    map<json>|INIT_ERROR expected;
|};

final readonly & PairwiseRow[] pairwiseRows = [
    {model: EMBED_V5_0_PRO, dimension: (), embeddingType: FLOAT, maxTokens: (), expected: {model: "embed-v5.0-pro", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END"}},
    {model: EMBED_V5_0_PRO, dimension: 256, embeddingType: INT8, maxTokens: 512, expected: {model: "embed-v5.0-pro", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", output_dimension: 256, max_tokens: 512}},
    {model: EMBED_V5_0_PRO, dimension: 2048, embeddingType: UINT8, maxTokens: (), expected: {model: "embed-v5.0-pro", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", output_dimension: 2048}},
    {model: EMBED_V5_0_PRO, dimension: 2048, embeddingType: INT8, maxTokens: 512, expected: {model: "embed-v5.0-pro", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", output_dimension: 2048, max_tokens: 512}},
    {model: EMBED_V5_0_PRO, dimension: 4096, embeddingType: FLOAT, maxTokens: 512, expected: INIT_ERROR},
    {model: EMBED_V5_0_FAST, dimension: (), embeddingType: INT8, maxTokens: 512, expected: {model: "embed-v5.0-fast", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", max_tokens: 512}},
    {model: EMBED_V5_0_FAST, dimension: 256, embeddingType: UINT8, maxTokens: (), expected: {model: "embed-v5.0-fast", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", output_dimension: 256}},
    {model: EMBED_V5_0_FAST, dimension: 2048, embeddingType: FLOAT, maxTokens: (), expected: {model: "embed-v5.0-fast", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END", output_dimension: 2048}},
    {model: EMBED_V5_0_FAST, dimension: 4096, embeddingType: UINT8, maxTokens: (), expected: INIT_ERROR},
    {model: EMBED_V5_0_FAST, dimension: 4096, embeddingType: INT8, maxTokens: 512, expected: INIT_ERROR},
    {model: EMBED_V4_0, dimension: (), embeddingType: UINT8, maxTokens: (), expected: {model: "embed-v4.0", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END"}},
    {model: EMBED_V4_0, dimension: 256, embeddingType: FLOAT, maxTokens: 512, expected: {model: "embed-v4.0", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END", output_dimension: 256, max_tokens: 512}},
    {model: EMBED_V4_0, dimension: 1536, embeddingType: FLOAT, maxTokens: (), expected: {model: "embed-v4.0", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END", output_dimension: 1536}},
    {model: EMBED_V4_0, dimension: 1536, embeddingType: INT8, maxTokens: 512, expected: {model: "embed-v4.0", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", output_dimension: 1536, max_tokens: 512}},
    {model: EMBED_V4_0, dimension: 1536, embeddingType: UINT8, maxTokens: (), expected: {model: "embed-v4.0", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", output_dimension: 1536}},
    {model: EMBED_V4_0, dimension: 768, embeddingType: FLOAT, maxTokens: 512, expected: INIT_ERROR},
    {model: EMBED_V4_0, dimension: 768, embeddingType: INT8, maxTokens: (), expected: INIT_ERROR},
    {model: EMBED_V4_0, dimension: 768, embeddingType: UINT8, maxTokens: 512, expected: INIT_ERROR},
    {model: EMBED_ENGLISH_V3_0, dimension: 1024, embeddingType: FLOAT, maxTokens: (), expected: INIT_ERROR},
    {model: EMBED_ENGLISH_V3_0, dimension: (), embeddingType: INT8, maxTokens: 512, expected: {model: "embed-english-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", max_tokens: 512}},
    {model: EMBED_ENGLISH_V3_0, dimension: (), embeddingType: UINT8, maxTokens: (), expected: {model: "embed-english-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END"}},
    {model: EMBED_MULTILINGUAL_V3_0, dimension: 1024, embeddingType: INT8, maxTokens: 512, expected: INIT_ERROR},
    {model: EMBED_MULTILINGUAL_V3_0, dimension: (), embeddingType: FLOAT, maxTokens: (), expected: {model: "embed-multilingual-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END"}},
    {model: EMBED_MULTILINGUAL_V3_0, dimension: (), embeddingType: UINT8, maxTokens: 512, expected: {model: "embed-multilingual-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", max_tokens: 512}},
    {model: EMBED_ENGLISH_LIGHT_V3_0, dimension: 1024, embeddingType: UINT8, maxTokens: (), expected: INIT_ERROR},
    {model: EMBED_ENGLISH_LIGHT_V3_0, dimension: (), embeddingType: FLOAT, maxTokens: 512, expected: {model: "embed-english-light-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END", max_tokens: 512}},
    {model: EMBED_ENGLISH_LIGHT_V3_0, dimension: (), embeddingType: INT8, maxTokens: (), expected: {model: "embed-english-light-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END"}},
    {model: EMBED_MULTILINGUAL_LIGHT_V3_0, dimension: 1024, embeddingType: FLOAT, maxTokens: 512, expected: INIT_ERROR},
    {model: EMBED_MULTILINGUAL_LIGHT_V3_0, dimension: (), embeddingType: INT8, maxTokens: (), expected: {model: "embed-multilingual-light-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END"}},
    {model: EMBED_MULTILINGUAL_LIGHT_V3_0, dimension: (), embeddingType: UINT8, maxTokens: 512, expected: {model: "embed-multilingual-light-v3.0", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", max_tokens: 512}},
    {model: CUSTOM_EMBED_MODEL, dimension: (), embeddingType: FLOAT, maxTokens: (), expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END"}},
    {model: CUSTOM_EMBED_MODEL, dimension: 1, embeddingType: FLOAT, maxTokens: 512, expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END", output_dimension: 1, max_tokens: 512}},
    {model: CUSTOM_EMBED_MODEL, dimension: 1, embeddingType: INT8, maxTokens: (), expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", output_dimension: 1}},
    {model: CUSTOM_EMBED_MODEL, dimension: 1, embeddingType: UINT8, maxTokens: 512, expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", output_dimension: 1, max_tokens: 512}},
    {model: CUSTOM_EMBED_MODEL, dimension: 300, embeddingType: FLOAT, maxTokens: (), expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["float"], truncate: "END", output_dimension: 300}},
    {model: CUSTOM_EMBED_MODEL, dimension: 300, embeddingType: INT8, maxTokens: 512, expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["int8"], truncate: "END", output_dimension: 300, max_tokens: 512}},
    {model: CUSTOM_EMBED_MODEL, dimension: 300, embeddingType: UINT8, maxTokens: (), expected: {model: "my-custom-embed-model", texts: ["a"], input_type: "search_query", embedding_types: ["uint8"], truncate: "END", output_dimension: 300}},
    {model: CUSTOM_EMBED_MODEL, dimension: 0, embeddingType: FLOAT, maxTokens: 512, expected: INIT_ERROR},
    {model: CUSTOM_EMBED_MODEL, dimension: 0, embeddingType: INT8, maxTokens: (), expected: INIT_ERROR},
    {model: CUSTOM_EMBED_MODEL, dimension: 0, embeddingType: UINT8, maxTokens: 512, expected: INIT_ERROR}
];

@test:Config {
    dataProvider: pairwiseCases
}
function testPairwiseCombination(int index, PairwiseRow row) returns error? {
    string marker = string `test-api-key-pairwise-${index}`;
    clearCapturedRequests(marker);
    EmbeddingProvider|ai:Error provider = new (marker, row.model, MOCK_SERVICE_URL,
        embeddingType = row.embeddingType, outputDimension = row.dimension, maxTokens = row.maxTokens
    );
    map<json>|INIT_ERROR expected = row.expected;
    if expected is INIT_ERROR {
        if provider !is ai:Error {
            test:assertFail(string `expected an init error for row ${index}`);
        }
        test:assertTrue(provider.message().includes("outputDimension"), provider.message());
        test:assertEquals(getCapturedRequests(marker).length(), 0);
        return;
    }
    if provider is ai:Error {
        test:assertFail(string `unexpected init error for row ${index}: ${provider.message()}`);
    }
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "a"});
    float[] vector = check embedding.ensureType();
    test:assertEquals(vector.length(), row.dimension ?: MOCK_DIMENSION);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].body, expected);
}

function pairwiseCases() returns map<[int, PairwiseRow]> {
    map<[int, PairwiseRow]> cases = {};
    foreach [int, PairwiseRow] [index, row] in pairwiseRows.enumerate() {
        cases[string `${index} ${row.model} ${row.dimension ?: "unset"} ${row.embeddingType} ${row.maxTokens ?: "unset"}`] =
            [index, row];
    }
    return cases;
}

@test:Config
function testPairwiseCoverage() {
    map<(int?)[]> dimensionLevels = {
        [EMBED_V5_0_PRO]: [(), 256, 2048, 4096],
        [EMBED_V5_0_FAST]: [(), 256, 2048, 4096],
        [EMBED_V4_0]: [(), 256, 1536, 768],
        [EMBED_ENGLISH_V3_0]: [(), 1024],
        [EMBED_MULTILINGUAL_V3_0]: [(), 1024],
        [EMBED_ENGLISH_LIGHT_V3_0]: [(), 1024],
        [EMBED_MULTILINGUAL_LIGHT_V3_0]: [(), 1024],
        [CUSTOM_EMBED_MODEL]: [(), 1, 300, 0]
    };
    EmbeddingType[] embeddingTypes = [FLOAT, INT8, UINT8];
    (int?)[] maxTokenLevels = [(), 512];

    map<boolean> covered = {};
    foreach PairwiseRow row in pairwiseRows {
        string[] values = [
            "m=" + row.model,
            "d=" + (row.dimension ?: "unset").toString(),
            "e=" + row.embeddingType,
            "t=" + (row.maxTokens ?: "unset").toString()
        ];
        foreach int i in 0 ..< values.length() {
            foreach int j in i + 1 ..< values.length() {
                covered[values[i] + "|" + values[j]] = true;
            }
        }
    }

    string[] required = [];
    string[] allDimensions = [];
    foreach [string, (int?)[]] [model, levels] in dimensionLevels.entries() {
        foreach int? level in levels {
            string dimension = "d=" + (level ?: "unset").toString();
            required.push("m=" + model + "|" + dimension);
            if allDimensions.indexOf(dimension) is () {
                allDimensions.push(dimension);
            }
        }
        foreach EmbeddingType embeddingType in embeddingTypes {
            required.push("m=" + model + "|e=" + embeddingType);
        }
        foreach int? maxTokens in maxTokenLevels {
            required.push("m=" + model + "|t=" + (maxTokens ?: "unset").toString());
        }
    }
    foreach string dimension in allDimensions {
        foreach EmbeddingType embeddingType in embeddingTypes {
            required.push(dimension + "|e=" + embeddingType);
        }
        foreach int? maxTokens in maxTokenLevels {
            required.push(dimension + "|t=" + (maxTokens ?: "unset").toString());
        }
    }
    foreach EmbeddingType embeddingType in embeddingTypes {
        foreach int? maxTokens in maxTokenLevels {
            required.push("e=" + embeddingType + "|t=" + (maxTokens ?: "unset").toString());
        }
    }

    string[] missing = required.filter(pair => !covered.hasKey(pair));
    test:assertEquals(missing, [], string `pairs not covered: ${string:'join(", ", ...missing)}`);
    foreach PairwiseRow row in pairwiseRows {
        (int?)[] levels = dimensionLevels[row.model] ?: [];
        test:assertTrue(levels.indexOf(row.dimension) !is (), string `${row.model} has no level ${row.dimension ?: "unset"}`);
    }
}

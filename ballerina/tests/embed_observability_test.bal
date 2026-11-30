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
    dataProvider: inputTokenCases
}
function testInputTokens(json payload, int? expected) {
    test:assertEquals(inputTokens(payload), expected);
}

function inputTokenCases() returns map<[json, int?]> => {
    "billed units": [{meta: {billed_units: {input_tokens: 12}}}, 12],
    "billed units decimal": [{meta: {billed_units: {input_tokens: 12.0d}}}, 12],
    "billed units float": [{meta: {billed_units: {input_tokens: 1.2e1}}}, 12],
    "billed units preferred": [{meta: {billed_units: {input_tokens: 7}, tokens: {input_tokens: 9}}}, 7],
    "tokens fallback": [{meta: {tokens: {input_tokens: 12}}}, 12],
    "tokens fallback float": [{meta: {tokens: {input_tokens: 1.2e1}}}, 12],
    "billed units without input tokens": [{meta: {billed_units: {output_tokens: 3}, tokens: {input_tokens: 5}}}, 5],
    "non-numeric tokens": [{meta: {billed_units: {input_tokens: "12"}}}, ()],
    "empty meta": [{meta: {}}, ()],
    "meta not an object": [{meta: "x"}, ()],
    "no meta": [{id: "x", embeddings: {}}, ()],
    "not an object": [[1, 2], ()],
    "null": [(), ()]
};

@test:Config
function testInputTokenTotalsAreSummed() {
    json[] windows = [
        {meta: {billed_units: {input_tokens: 96}}},
        {meta: {tokens: {input_tokens: 1.2e1}}},
        {id: "no-meta"},
        {meta: {billed_units: {input_tokens: 2.0d}}}
    ];
    int? total = ();
    foreach json payload in windows {
        total = addInputTokens(total, payload);
    }
    test:assertEquals(total, 110);
}

@test:Config
function testInputTokenTotalsWithoutTokens() {
    int? total = addInputTokens((), {id: "a"});
    total = addInputTokens(total, {meta: {}});
    test:assertEquals(total, ());
    test:assertEquals(addInputTokens(5, {id: "b"}), 5);
}

@test:Config
function testEmbedAndBatchEmbedWithObservability() returns error? {
    string marker = "test-api-key-emb-observe";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, inputType = SEARCH_QUERY);
    ai:Embedding embedding = check provider->embed(<ai:TextChunk>{content: "hello"});
    ai:Embedding[] embeddings = check provider->batchEmbed([<ai:TextChunk>{content: "hello"}]);
    test:assertEquals(embedding, mockVector(0, 0));
    test:assertEquals(embeddings, [mockVector(1, 0)]);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 2);
    test:assertEquals(captured[0].body, captured[1].body);
}

@test:Config
function testEmbedAndBatchEmbedErrorsWithObservability() returns error? {
    EmbeddingProvider provider = check new ("test-api-key-emb-observe-error", EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding|ai:Error single = provider->embed(<ai:TextChunk>{content: "STATUS_400:invalid request: bad"});
    ai:Embedding[]|ai:Error batch = provider->batchEmbed([<ai:TextChunk>{content: "STATUS_400:invalid request: bad"}]);
    if single !is ai:LlmError || single is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmError from embed");
    }
    if batch !is ai:LlmError || batch is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmError from batchEmbed");
    }
    test:assertEquals(single.message(), "Cohere API request failed with status 400: invalid request: bad");
    test:assertEquals(batch.message(), single.message());
    test:assertEquals(batch.detail().toString(), single.detail().toString());
}

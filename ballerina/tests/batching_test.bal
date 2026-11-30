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
    dataProvider: batchSizes
}
function testBatchEmbedWindows(int count, int[] windowSizes) returns error? {
    string marker = string `test-api-key-batch-windows-${count}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:Embedding[] embeddings = check provider->batchEmbed(textChunks(count));

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), windowSizes.length());
    int offset = 0;
    foreach int window in 0 ..< captured.length() {
        json textsJson = check captured[window].body.texts;
        string[] texts = check textsJson.cloneWithType();
        test:assertEquals(texts.length(), windowSizes[window]);
        test:assertEquals(texts[0], string `text ${offset}`);
        test:assertEquals(texts[texts.length() - 1], string `text ${offset + windowSizes[window] - 1}`);
        offset += windowSizes[window];
    }

    test:assertEquals(embeddings.length(), count);
    foreach int i in 0 ..< count {
        test:assertEquals(embeddings[i], mockVector(i / MAX_TEXTS_PER_REQUEST, i % MAX_TEXTS_PER_REQUEST));
    }
}

function batchSizes() returns map<[int, int[]]> => {
    "96 chunks": [96, [96]],
    "97 chunks": [97, [96, 1]],
    "250 chunks": [250, [96, 96, 58]]
};

@test:Config
function testBatchEmbedStopsAtFailingWindow() returns error? {
    string marker = "test-api-key-batch-window-failure";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:TextChunk[] chunks = textChunks(250);
    chunks[MAX_TEXTS_PER_REQUEST] = {content: "STATUS_500"};
    ai:Embedding[]|ai:Error embeddings = provider->batchEmbed(chunks);
    if embeddings !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError from the second window");
    }
    test:assertTrue(embeddings.message().includes("500"), embeddings.message());
    test:assertEquals(getCapturedRequests(marker).length(), 2);
}

function textChunks(int count) returns ai:TextChunk[] =>
    from int i in 0 ..< count
select {content: string `text ${i}`};

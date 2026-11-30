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

final readonly & ai:TextChunk[] KNOWLEDGE_BASE_CHUNKS = [
    {content: "Cohere builds language models."},
    {content: "Ballerina is a programming language."},
    {content: "Vectors capture meaning."}
];

@test:Config
function testKnowledgeBaseIngestAndRetrieve() returns error? {
    string marker = "test-api-key-kb-default";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    ai:VectorKnowledgeBase knowledgeBase = new (check new ai:InMemoryVectorStore(), provider);

    check knowledgeBase.ingest(KNOWLEDGE_BASE_CHUNKS);
    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(check captured[0].body.texts, KNOWLEDGE_BASE_CHUNKS.map(c => c.content));
    test:assertEquals(check captured[0].body.input_type, "search_document");

    ai:QueryMatch[] matches = check knowledgeBase.retrieve("query text");
    captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 2);
    test:assertEquals(check captured[1].body.texts, ["query text"]);
    test:assertEquals(check captured[1].body.input_type, "search_query");
    test:assertTrue(matches.length() >= 1);
    string[] contents = KNOWLEDGE_BASE_CHUNKS.map(c => c.content);
    foreach ai:QueryMatch 'match in matches {
        test:assertTrue(contents.indexOf(<string>'match.chunk.content) !is (), 'match.chunk.toString());
    }
}

@test:Config
function testKnowledgeBaseWithFixedInputType() returns error? {
    string marker = "test-api-key-kb-classification";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL, inputType = CLASSIFICATION);
    ai:VectorKnowledgeBase knowledgeBase = new (check new ai:InMemoryVectorStore(), provider);

    check knowledgeBase.ingest(KNOWLEDGE_BASE_CHUNKS);
    ai:QueryMatch[] matches = check knowledgeBase.retrieve("query text");
    test:assertTrue(matches.length() >= 1);

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 2);
    test:assertEquals(check captured[0].body.texts, KNOWLEDGE_BASE_CHUNKS.map(c => c.content));
    test:assertEquals(check captured[0].body.input_type, "classification");
    test:assertEquals(check captured[1].body.input_type, "classification");
}

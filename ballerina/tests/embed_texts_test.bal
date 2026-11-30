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
    dataProvider: textEdgeCases
}
function testTextsSentUnchanged(string[] texts) returns error? {
    string marker = string `test-api-key-texts-${texts.length()}-${texts[0].length()}`;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);

    ai:Embedding[] embeddings = check provider->batchEmbed(from string text in texts
        select <ai:TextChunk>{content: text});
    test:assertEquals(embeddings.length(), texts.length());
    _ = check provider->embed(<ai:TextChunk>{content: texts[0]});

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 2);
    test:assertEquals(check captured[0].body.texts, texts);
    test:assertEquals(check captured[1].body.texts, [texts[0]]);
}

function textEdgeCases() returns map<[string[]]> => {
    "CJK, emoji and RTL": [["你好，世界", "日本語のテキスト", "😀👍🏽🇱🇰", "مرحبا بالعالم", "שלום עולם"]],
    "empty and whitespace": [["", " ", "   ", "\t\n"]],
    "JSON special characters": [["say \"hi\"", "back\\slash \\\" \\n", "line 1\nline 2\r\n", "tab\there", "{\"a\": [1]}"]]
};

@test:Config
function testLargeTextSentIntact() returns error? {
    string marker = "test-api-key-large-text";
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);
    string text = repeatText("abcdefghij", 20480);
    _ = check provider->embed(<ai:TextChunk>{content: text});

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    json texts = check captured[0].body.texts;
    string[] sent = check texts.cloneWithType();
    test:assertEquals(sent[0].length(), 204800);
    test:assertTrue(sent[0] == text);
}

@test:Config
function testServerRejectsEmptyText() returns error? {
    string marker = "test-api-key-empty-text" + REJECT_EMPTY_SUFFIX;
    clearCapturedRequests(marker);
    EmbeddingProvider provider = check new (marker, EMBED_V5_0_PRO, serviceUrl = MOCK_SERVICE_URL);

    ai:Embedding[]|ai:Error embeddings = provider->batchEmbed(<ai:TextChunk[]>[{content: "a"}, {content: ""}]);
    if embeddings !is ai:LlmError {
        test:assertFail("expected an ai:LlmError for an empty text rejected by the server");
    }
    test:assertFalse(embeddings is ai:LlmConnectionError);
    test:assertTrue(embeddings.message().includes(EMPTY_TEXT_MESSAGE), embeddings.message());
    test:assertEquals(getCapturedRequests(marker).length(), 1);
}

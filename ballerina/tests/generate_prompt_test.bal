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

const GEN_CAT_URL = "https://example.com/cat.png";
const GEN_DOG_URL = "https://example.com/dog.jpg";

isolated function userContent(string marker) returns json|error {
    json[] messages = check (check chatBody(marker))["messages"].ensureType();
    return messages[messages.length() - 1].content;
}

@test:Config
function testGeneratePromptTextInsertionsBecomeOneString() returns error? {
    string marker = "test-api-key-generate-prompt-text";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string name = "Alice";
    int count = 3;
    decimal price = 2.5;
    ai:TextDocument doc = {content: "doc text"};
    ai:TextChunk chunk = {content: "chunk text"};
    ai:TextDocument[] docs = [{content: "d1"}, {content: "d2"}];
    ai:TextChunk[] chunks = [{content: "c1"}, {content: "c2"}];
    string reply = check provider->generate(`TEXT:${name} ${count} ${price} ${doc} ${chunk} ${docs} ${chunks}.`);
    test:assertEquals(reply, "Alice 3 2.5 doc text chunk text d1\nd2 c1\nc2.");
    test:assertEquals(check userContent(marker), "TEXT:Alice 3 2.5 doc text chunk text d1\nd2 c1\nc2.");
}

@test:Config
function testGeneratePromptTextOnRecordTarget() returns error? {
    string marker = "test-api-key-generate-prompt-text-record";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:TextDocument doc = {content: "{\"name\": \"Alice\", \"age\": 30}"};
    GenPerson person = check provider->generate(`TOOL:getResults:${doc}`);
    test:assertEquals(person, {name: "Alice", age: 30});
    test:assertEquals(check userContent(marker), "TOOL:getResults:{\"name\": \"Alice\", \"age\": 30}");
}

@test:Config
function testGeneratePromptImageUrl() returns error? {
    string marker = "test-api-key-generate-prompt-image-url";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ImageDocument image = {content: GEN_CAT_URL};
    string reply = check provider->generate(`TEXT:Describe ${image} briefly.`);
    test:assertEquals(reply, "Describe  briefly.");
    test:assertEquals(check userContent(marker), [
                {'type: "text", text: "TEXT:Describe "},
                {'type: "image_url", image_url: {url: GEN_CAT_URL}},
                {'type: "text", text: " briefly."}
            ]);
}

@test:Config
function testGeneratePromptImageAtEdges() returns error? {
    string marker = "test-api-key-generate-prompt-image-edges";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ImageDocument image = {content: GEN_CAT_URL};
    GenPerson _ = check provider->generate(`${image}TOOL:getResults:{"name": "Alice", "age": 30}`);
    test:assertEquals(check userContent(marker), [
                {'type: "image_url", image_url: {url: GEN_CAT_URL}},
                {'type: "text", text: "TOOL:getResults:{\"name\": \"Alice\", \"age\": 30}"}
            ]);
}

@test:Config
function testGeneratePromptImageArray() returns error? {
    string marker = "test-api-key-generate-prompt-image-array";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ImageDocument[] images = [{content: GEN_CAT_URL}, {content: GEN_DOG_URL}];
    string _ = check provider->generate(`TEXT:Compare ${images} now.`);
    test:assertEquals(check userContent(marker), [
                {'type: "text", text: "TEXT:Compare "},
                {'type: "image_url", image_url: {url: GEN_CAT_URL}},
                {'type: "image_url", image_url: {url: GEN_DOG_URL}},
                {'type: "text", text: " now."}
            ]);
}

@test:Config
function testGeneratePromptThreeImageArray() returns error? {
    string marker = "test-api-key-generate-prompt-three-images";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string birdUrl = "https://example.com/bird.gif";
    ai:ImageDocument[] images = [{content: GEN_CAT_URL}, {content: GEN_DOG_URL}, {content: birdUrl}];
    string _ = check provider->generate(`TEXT:Compare ${images} now.`);
    json[] parts = check (check userContent(marker)).ensureType();
    test:assertEquals(parts, [
                {'type: "text", text: "TEXT:Compare "},
                {'type: "image_url", image_url: {url: GEN_CAT_URL}},
                {'type: "image_url", image_url: {url: GEN_DOG_URL}},
                {'type: "image_url", image_url: {url: birdUrl}},
                {'type: "text", text: " now."}
            ]);
    test:assertTrue(parts.indexOf({'type: "text", text: "\n"}) is ());
}

@test:Config
function testGeneratePromptMixedDocumentArray() returns error? {
    string marker = "test-api-key-generate-prompt-mixed-array";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:Document[] documents = [
        <ai:TextDocument>{content: "a"},
        <ai:ImageDocument>{content: GEN_CAT_URL},
        <ai:TextDocument>{content: "b"}
    ];
    string _ = check provider->generate(`TEXT:See ${documents} end.`);
    json[] parts = check (check userContent(marker)).ensureType();
    test:assertEquals(parts, [
                {'type: "text", text: "TEXT:See a"},
                {'type: "image_url", image_url: {url: GEN_CAT_URL}},
                {'type: "text", text: "b end."}
            ]);
    foreach json part in parts {
        json text = part is map<json> ? part["text"] : ();
        if text is string {
            test:assertNotEquals(text.trim(), "", "whitespace-only text part");
        }
    }
}

@test:Config
function testGeneratePromptMixedArrayKeepsTextSeparators() returns error? {
    string marker = "test-api-key-generate-prompt-mixed-separators";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    (ai:Document|ai:Chunk)[] documents = [
        <ai:TextDocument>{content: "a"},
        <ai:TextChunk>{content: "b"},
        <ai:ImageDocument>{content: GEN_CAT_URL},
        <ai:TextDocument>{content: "c"},
        <ai:TextDocument>{content: "d"}
    ];
    string _ = check provider->generate(`TEXT:${documents}`);
    test:assertEquals(check userContent(marker), [
                {'type: "text", text: "TEXT:a\nb"},
                {'type: "image_url", image_url: {url: GEN_CAT_URL}},
                {'type: "text", text: "c\nd"}
            ]);
}

@test:Config
function testGeneratePromptImageBytesWithMimeType() returns error? {
    string marker = "test-api-key-generate-prompt-image-bytes";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    byte[] bytes = [1, 2, 3, 250];
    ai:ImageDocument image = {content: bytes, metadata: {mimeType: "image/png"}};
    string _ = check provider->generate(`TEXT:What is in ${image}?`);
    test:assertEquals(check userContent(marker), [
                {'type: "text", text: "TEXT:What is in "},
                {'type: "image_url", image_url: {url: "data:image/png;base64,AQID+g=="}},
                {'type: "text", text: "?"}
            ]);
}

@test:Config
function testGeneratePromptImageBytesWithoutMimeType() returns error? {
    string marker = "test-api-key-generate-prompt-image-no-mime";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    byte[] bytes = [1, 2, 3];
    ai:ImageDocument image = {content: bytes};
    string|ai:Error reply = provider->generate(`TEXT:What is in ${image}?`);
    if reply !is ai:Error {
        test:assertFail("expected an ai:Error");
    }
    test:assertEquals(reply.message(), "Image documents with byte content need 'metadata.mimeType'.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function unsupportedPromptDocuments() returns map<[ai:Document]> {
    byte[] bytes = [1, 2, 3];
    return {
        "audio url": [<ai:AudioDocument>{content: "https://example.com/a.mp3"}],
        "audio bytes": [<ai:AudioDocument>{content: bytes}],
        "file bytes": [<ai:FileDocument>{content: bytes}],
        "file id": [<ai:FileDocument>{content: {fileId: "file-1"}}],
        "binary": [<ai:BinaryDocument>{content: bytes}]
    };
}

@test:Config {dataProvider: unsupportedPromptDocuments}
function testGeneratePromptUnsupportedDocument(ai:Document document) returns error? {
    string marker = string `test-api-key-generate-prompt-unsupported-${document.'type}`;
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    string|ai:Error text = provider->generate(`TEXT:Read ${document}`);
    GenPerson|ai:Error person = provider->generate(`TOOL:getResults:{} ${document}`);
    ai:Document[] documents = [document];
    string|ai:Error inArray = provider->generate(`TEXT:Read ${documents}`);
    foreach anydata|ai:Error result in [text, person, inArray] {
        if result !is ai:Error {
            test:assertFail("expected an ai:Error");
        }
        test:assertEquals(result.message(), "Only text and image documents are supported in generate prompts.");
    }
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

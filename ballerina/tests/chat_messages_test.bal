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

// Sends the messages and returns the `messages` array of the captured request.
function sentMessages(string marker, ai:ChatMessage[] messages) returns json[]|error {
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    _ = check provider->chat(messages);
    map<json> body = check chatBody(marker);
    return body.get("messages").ensureType();
}

@test:Config
function testMessageOrderPreserved() returns error? {
    json[] messages = check sentMessages("test-api-key-chat-order", [
                {role: ai:SYSTEM, content: "You are helpful."},
                {role: ai:USER, content: "What is 2 + 2?"},
                {role: ai:ASSISTANT, content: "4"},
                {role: ai:USER, content: "And 3 + 3?"}
            ]);
    test:assertEquals(messages, [
                {role: "system", content: "You are helpful."},
                {role: "user", content: "What is 2 + 2?"},
                {role: "assistant", content: "4"},
                {role: "user", content: "And 3 + 3?"}
            ]);
}

@test:Config
function testAssistantHistoryWithContent() returns error? {
    json[] messages = check sentMessages("test-api-key-chat-assistant-history", [
                {role: ai:USER, content: "hi"},
                {role: ai:ASSISTANT, content: "Hello! How can I help?", toolCalls: ()},
                {role: ai:USER, content: "bye"}
            ]);
    test:assertEquals(messages[1], {role: "assistant", content: "Hello! How can I help?"});
}

@test:Config {
    dataProvider: emptyAssistantMessages
}
function testEmptyAssistantHistoryLeftOut(ai:ChatAssistantMessage assistant) returns error? {
    json[] messages = check sentMessages("test-api-key-chat-empty-assistant", [
                {role: ai:SYSTEM, content: "sys"},
                {role: ai:USER, content: "first"},
                assistant,
                {role: ai:USER, content: "second"}
            ]);
    test:assertEquals(messages, [
                {role: "system", content: "sys"},
                {role: "user", content: "first"},
                {role: "user", content: "second"}
            ]);
}

function emptyAssistantMessages() returns map<[ai:ChatAssistantMessage]> => {
    "nil content": [{role: ai:ASSISTANT, content: ()}],
    "empty content": [{role: ai:ASSISTANT, content: ""}],
    "empty content, empty tool calls": [{role: ai:ASSISTANT, content: "", toolCalls: []}]
};

@test:Config
function testMessageNameNotSent() returns error? {
    json[] messages = check sentMessages("test-api-key-chat-name", [
                {role: ai:SYSTEM, content: "sys", name: "rules"},
                {role: ai:USER, content: "hi", name: "alice"}
            ]);
    test:assertEquals(messages, [{role: "system", content: "sys"}, {role: "user", content: "hi"}]);
}

@test:Config
function testPromptWithValueInsertions() returns error? {
    string name = "Alice";
    int age = 30;
    decimal height = 1.75;
    boolean member = true;
    json[] messages = check sentMessages("test-api-key-chat-prompt-values", [
                {role: ai:SYSTEM, content: `Greet ${name}.`},
                {role: ai:USER, content: `Name ${name}, age ${age}, height ${height}, member ${member}.`}
            ]);
    test:assertEquals(messages, [
                {role: "system", content: "Greet Alice."},
                {role: "user", content: "Name Alice, age 30, height 1.75, member true."}
            ]);
}

@test:Config
function testPromptWithTextDocumentInsertions() returns error? {
    ai:TextDocument doc = {content: "doc text"};
    ai:TextChunk chunk = {content: "chunk text"};
    ai:TextDocument[] docs = [{content: "d1"}, {content: "d2"}];
    ai:TextChunk[] chunks = [{content: "c1"}, {content: "c2"}];
    json[] messages = check sentMessages("test-api-key-chat-prompt-docs", [
                {role: ai:USER, content: `Doc:${doc}|Chunk:${chunk}|Docs:${docs}|Chunks:${chunks}|end`}
            ]);
    test:assertEquals(messages, [{role: "user", content: "Doc:doc text |Chunk:chunk text |Docs:d1 d2 |Chunks:c1 c2 |end"}]);
}

@test:Config {
    dataProvider: unsupportedDocuments
}
function testPromptWithNonTextDocumentFails(ai:Document document) returns error? {
    string marker = "test-api-key-chat-prompt-unsupported";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([{role: ai:USER, content: `Describe ${document}`}]);
    if response !is ai:Error {
        test:assertFail("expected an ai:Error for a non-text document");
    }
    test:assertEquals(response.message(), "Only Text Documents are currently supported.");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

function unsupportedDocuments() returns map<[ai:Document]> => {
    "image": [<ai:ImageDocument>{content: "https://example.com/cat.png"}],
    "audio": [<ai:AudioDocument>{content: "https://example.com/cat.mp3"}],
    "file": [<ai:FileDocument>{content: "https://example.com/cat.pdf"}]
};

@test:Config
function testSystemMessageAfterUserKeepsPosition() returns error? {
    json[] messages = check sentMessages("test-api-key-chat-late-system", [
                {role: ai:USER, content: "hi"},
                {role: ai:SYSTEM, content: "late system"},
                {role: ai:USER, content: "again"}
            ]);
    test:assertEquals(messages, [
                {role: "user", content: "hi"},
                {role: "system", content: "late system"},
                {role: "user", content: "again"}
            ]);
}

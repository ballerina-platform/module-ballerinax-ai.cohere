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
import ballerina/http;
import ballerina/test;

@test:Config
function testModelProviderInitWithDefaults() {
    ModelProvider|ai:Error provider = new ("test-api-key", COMMAND_A_03_2025);
    test:assertTrue(provider is ModelProvider);
    if provider is ModelProvider {
        ai:ModelProvider modelProvider = provider;
        test:assertTrue(modelProvider is ModelProvider);
    }
}

@test:Config
function testEmbeddingProviderInitWithDefaults() {
    EmbeddingProvider|ai:Error provider = new ("test-api-key", EMBED_V5_0_PRO);
    test:assertTrue(provider is EmbeddingProvider);
    if provider is EmbeddingProvider {
        ai:EmbeddingProvider embeddingProvider = provider;
        test:assertTrue(embeddingProvider is EmbeddingProvider);
    }
}

@test:Config
function testMockCapturesEmbedRequest() returns error? {
    string marker = "test-api-key-mock-embed";
    clearCapturedRequests(marker);
    http:Client mock = check new (MOCK_SERVICE_URL, auth = {token: marker});
    json body = {
        model: "embed-v5.0-pro",
        texts: ["hello"],
        input_type: "search_query",
        embedding_types: ["float"],
        truncate: "END"
    };
    http:Response response = check mock->post("/v2/embed", body);
    test:assertEquals(response.statusCode, 200);
    json payload = check response.getJsonPayload();
    float[][] vectors = check (check payload.embeddings.'float).cloneWithType();
    test:assertEquals(vectors, [mockVector(0, 0)]);

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].path, "/v2/embed");
    test:assertEquals(captured[0].body, body);
    test:assertEquals(captured[0].headers["authorization"], "Bearer " + marker);
}

@test:Config
function testMockCapturesChatRequest() returns error? {
    string marker = "test-api-key-mock-chat";
    clearCapturedRequests(marker);
    http:Client mock = check new (MOCK_SERVICE_URL, auth = {token: marker});
    json body = {
        model: "command-a-03-2025",
        messages: [{role: "user", content: "TEXT:hi there"}],
        max_tokens: 4096
    };
    http:Response response = check mock->post("/v2/chat", body);
    test:assertEquals(response.statusCode, 200);
    json payload = check response.getJsonPayload();
    test:assertEquals(check payload.finish_reason, "COMPLETE");
    test:assertEquals(check payload.message.content, [{'type: "text", text: "hi there"}]);

    CapturedRequest[] captured = getCapturedRequests(marker);
    test:assertEquals(captured.length(), 1);
    test:assertEquals(captured[0].path, "/v2/chat");
    test:assertEquals(captured[0].body, body);
    test:assertEquals(captured[0].headers["authorization"], "Bearer " + marker);
}

@test:Config
function testMockFailThenOkCounterPerMarker() returns error? {
    string marker = "test-api-key-mock-fail-then-ok";
    clearCapturedRequests(marker);
    http:Client mock = check new (MOCK_SERVICE_URL, auth = {token: marker});
    json body = {model: "embed-v5.0-pro", texts: ["FAIL_THEN_OK_2_503"], embedding_types: ["float"]};
    int[] statuses = [];
    foreach int i in 0 ..< 3 {
        http:Response response = check mock->post("/v2/embed", body);
        statuses.push(response.statusCode);
    }
    test:assertEquals(statuses, [503, 503, 200]);
    test:assertEquals(getCapturedRequests(marker).length(), 3);

    clearCapturedRequests(marker);
    test:assertEquals(getCapturedRequests(marker).length(), 0);
    http:Response response = check mock->post("/v2/embed", body);
    test:assertEquals(response.statusCode, 503);
}

@test:Config
function testMockChatScripts() returns error? {
    string marker = "test-api-key-mock-scripts";
    clearCapturedRequests(marker);
    http:Client mock = check new (MOCK_SERVICE_URL, auth = {token: marker});
    json toolReply = check chatMock(mock, "TOOL:getWeather:{\"city\":\"Colombo\"}|getTime:{}");
    test:assertEquals(check toolReply.finish_reason, "TOOL_CALL");
    test:assertEquals(check toolReply.message.tool_calls, [
                {id: "call_0_getWeather", 'type: "function", 'function: {name: "getWeather", arguments: "{\"city\":\"Colombo\"}"}},
                {id: "call_1_getTime", 'type: "function", 'function: {name: "getTime", arguments: "{}"}}
            ]);
    json finishReply = check chatMock(mock, "FINISH:STOP_SEQUENCE");
    test:assertEquals(check finishReply.finish_reason, "STOP_SEQUENCE");
    json thinkingReply = check chatMock(mock, "THINKING");
    json[] blocks = check (check thinkingReply.message.content).ensureType();
    test:assertEquals(blocks.length(), 2);
    json citationsReply = check chatMock(mock, "CITATIONS");
    test:assertTrue(citationsReply.message.citations is json[]);

    http:Response response = check mock->post("/v2/chat", {messages: [{role: "user", content: "STATUS_400:invalid request: bad"}]});
    test:assertEquals(response.statusCode, 400);
    test:assertEquals(check response.getJsonPayload(), {id: "x", message: "invalid request: bad"});
    response = check mock->post("/v2/chat", {messages: [{role: "user", content: "STATUS_500_EMPTY"}]});
    test:assertEquals(response.statusCode, 500);
    string|error text = response.getTextPayload();
    test:assertTrue(text is error || text == "");
}

function chatMock(http:Client mock, string text) returns json|error {
    http:Response response = check mock->post("/v2/chat", {messages: [{role: "user", content: [{'type: "text", text}]}]});
    test:assertEquals(response.statusCode, 200);
    return response.getJsonPayload();
}

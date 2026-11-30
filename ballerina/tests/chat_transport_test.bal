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

@test:Config
function testChatTimeout() returns error? {
    ModelProvider provider = check new ("test-api-key-chat-timeout", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, timeout = 1);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([{role: ai:USER, content: "SLOW"}]);
    if response !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError");
    }
    test:assertTrue(response.message().startsWith("Failed to reach the Cohere API"), response.message());
}

@test:Config
function testChatAndEmbedConnectionRefused() returns error? {
    string unusedUrl = "http://localhost:9398";
    ModelProvider chatProvider = check new ("test-api-key-chat-refused", COMMAND_A_03_2025, serviceUrl = unusedUrl);
    EmbeddingProvider embedProvider = check new ("test-api-key-chat-refused", EMBED_V5_0_PRO, serviceUrl = unusedUrl);
    ai:ChatAssistantMessage|ai:Error chatResult = chatProvider->chat([{role: ai:USER, content: "hello"}]);
    ai:Embedding|ai:Error embedResult = embedProvider->embed(<ai:TextChunk>{content: "hello"});
    if chatResult !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError from chat");
    }
    if embedResult !is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmConnectionError from embed");
    }
    string prefix = string `Failed to reach the Cohere API at '${unusedUrl}'`;
    test:assertTrue(chatResult.message().startsWith(prefix), chatResult.message());
    test:assertTrue(embedResult.message().startsWith(prefix), embedResult.message());
}

@test:Config {
    dataProvider: usageHelperCases
}
function testUsageHelper(json usage, int? inputTokens, int? outputTokens) {
    json payload = {id: "x", usage};
    test:assertEquals(usageTokens(payload, "input_tokens"), inputTokens);
    test:assertEquals(usageTokens(payload, "output_tokens"), outputTokens);
}

function usageHelperCases() returns map<[json, int?, int?]> => {
    "tokens int": [{tokens: {input_tokens: 12, output_tokens: 12}}, 12, 12],
    "tokens decimal": [{tokens: {input_tokens: 12.0d, output_tokens: 12.0d}}, 12, 12],
    "tokens float": [{tokens: {input_tokens: 1.2e1, output_tokens: 1.2e1}}, 12, 12],
    "billed units int": [{billed_units: {input_tokens: 12, output_tokens: 12}}, 12, 12],
    "billed units decimal": [{billed_units: {input_tokens: 12.0d, output_tokens: 12.0d}}, 12, 12],
    "billed units float": [{billed_units: {input_tokens: 1.2e1, output_tokens: 1.2e1}}, 12, 12],
    "tokens preferred": [{billed_units: {input_tokens: 7, output_tokens: 1}, tokens: {input_tokens: 12, output_tokens: 3}}, 12, 3],
    "per-key fallback": [{billed_units: {output_tokens: 4}, tokens: {input_tokens: 12}}, 12, 4],
    "empty usage": [{}, (), ()],
    "non-numeric": [{tokens: {input_tokens: "12"}}, (), ()],
    "usage not an object": ["x", (), ()],
    "no usage": [(), (), ()]
};

@test:Config
function testUsageHelperWithoutObject() {
    test:assertEquals(usageTokens([1, 2], "input_tokens"), ());
    test:assertEquals(usageTokens((), "output_tokens"), ());
}

@test:Config
function testChatWithObservability() returns error? {
    string marker = "test-api-key-chat-observe";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL, temperature = 0.3);
    ai:ChatAssistantMessage response = check provider->chat([{role: ai:USER, content: "TEXT:observed"}], stop = "END");
    test:assertEquals(response, <ai:ChatAssistantMessage>{role: ai:ASSISTANT, content: "observed", toolCalls: ()});
    ai:ChatAssistantMessage toolResponse = check provider->chat([{role: ai:USER, content: "TOOL:getWeather:{}"}],
        [{name: "getWeather", description: "Gets the weather."}]);
    test:assertEquals(toolResponse.toolCalls, [{name: "getWeather", arguments: {}, id: "call_0_getWeather"}]);
    test:assertEquals(getCapturedRequests(marker).length(), 2);
}

@test:Config
function testChatErrorsWithObservability() returns error? {
    ModelProvider provider = check new ("test-api-key-chat-observe-error", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    ai:ChatAssistantMessage|ai:Error response = provider->chat([
        {role: ai:USER, content: "STATUS_400:invalid request: bad"}
    ]);
    if response !is ai:LlmError || response is ai:LlmConnectionError {
        test:assertFail("expected an ai:LlmError");
    }
    test:assertEquals(response.message(), "Cohere API request failed with status 400: invalid request: bad");
    HttpErrorDetail detail = check response.detail().ensureType();
    test:assertEquals(detail.statusCode, 400);
    ai:ChatAssistantMessage|ai:Error invalid = provider->chat([{role: ai:USER, content: "MALFORMED_NO_MESSAGE"}]);
    test:assertTrue(invalid is ai:LlmInvalidResponseError);
}

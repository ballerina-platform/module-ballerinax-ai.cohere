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
import ballerina/ai.observe;
import ballerina/http;
import ballerina/jballerina.java;

# Cohere chat models for agents, tool calling and structured output.
@display {label: "Cohere Model Provider"}
public isolated client class ModelProvider {
    *ai:ModelProvider;
    private final http:Client httpClient;
    private final string serviceUrl;
    private final string modelType;
    private final int maxTokens;
    private final decimal? temperature;
    private final SafetyMode? safetyMode;
    private final Thinking? & readonly thinking;
    private final boolean? strictTools;

    # Initializes the Cohere model provider with the given connection configuration.
    #
    # + apiKey - The Cohere API key; may be empty only with a custom `serviceUrl`
    # + modelType - The Cohere chat model name, or any Cohere model ID
    # + serviceUrl - The base URL of the Cohere API or a private deployment
    # + maxTokens - Maximum output tokens per response; at least 1
    # + temperature - Sampling temperature; 0 or more. Unset: model default
    # + safetyMode - Safety instruction mode. Unset: Cohere default (`CONTEXTUAL`)
    # + thinking - Reasoning settings for reasoning models. Unset: model default
    # + strictTools - Force tool calls to follow the tool schemas. Unset: Cohere default
    # + connectionConfig - Additional HTTP connection configuration
    # + return - `nil` on successful initialization; otherwise, returns an `ai:Error`
    public isolated function init(@display {label: "Authentication"} string apiKey,
            @display {label: "Model Type"} COHERE_MODEL_NAMES|string modelType,
            @display {label: "Service URL"} string serviceUrl = DEFAULT_COHERE_SERVICE_URL,
            @display {label: "Maximum Tokens"} int maxTokens = DEFAULT_MAX_TOKEN_COUNT,
            @display {label: "Temperature"} decimal? temperature = (),
            @display {label: "Safety Mode"} SafetyMode? safetyMode = (),
            @display {label: "Thinking"} Thinking? thinking = (),
            @display {label: "Strict Tools"} boolean? strictTools = (),
            @display {label: "Connection Configuration"} *ConnectionConfig connectionConfig) returns ai:Error? {
        string model = modelType;
        check validateChatParameters(model, maxTokens, temperature, thinking);
        string url = check validateConnection(serviceUrl, apiKey);
        http:Client|error httpClient = new (url, toHttpClientConfig(connectionConfig, apiKey));
        if httpClient is error {
            return error ai:Error("Failed to initialize the Cohere model provider", httpClient);
        }
        self.httpClient = httpClient;
        self.serviceUrl = url;
        self.modelType = model;
        self.maxTokens = maxTokens;
        self.temperature = temperature;
        self.safetyMode = safetyMode;
        self.thinking = thinking.cloneReadOnly();
        self.strictTools = strictTools;
    }

    # Sends a chat request to the Cohere model.
    #
    # + messages - List of chat messages or a user message
    # + tools - Tool definitions the model may call
    # + stop - Stop sequence that ends the response
    # + return - The assistant message, or an `ai:Error`
    isolated remote function chat(ai:ChatMessage[]|ai:ChatUserMessage messages, ai:ChatCompletionFunctions[] tools = [],
            string? stop = ()) returns ai:ChatAssistantMessage|ai:Error {
        observe:ChatSpan span = observe:createChatSpan(self.modelType);
        span.addProvider(PROVIDER_NAME);
        map<json>|ai:Error request = self.buildChatRequest(messages, tools, stop);
        if request is ai:Error {
            span.close(request);
            return request;
        }
        span.addInputMessages(request["messages"]);
        decimal? temperature = self.temperature;
        if temperature is decimal {
            span.addTemperature(temperature);
        }
        if stop is string && stop != "" {
            span.addStopSequence(stop);
        }
        json cohereTools = request["tools"];
        if cohereTools is json[] {
            span.addTools(cohereTools);
        }

        json|ai:Error payload = postJson(self.httpClient, CHAT_PATH, request, self.serviceUrl);
        if payload is ai:Error {
            span.close(payload);
            return payload;
        }
        addResponseDetails(span, payload);
        ai:ChatAssistantMessage|ai:Error response = toAssistantMessage(payload);
        if response is ai:Error {
            span.close(response);
            return response;
        }
        span.addResponseModel(self.modelType);
        span.addOutputMessages(response);
        span.addOutputType(observe:TEXT);
        span.close();
        return response;
    }

    private isolated function buildChatRequest(ai:ChatMessage[]|ai:ChatUserMessage messages,
            ai:ChatCompletionFunctions[] tools, string? stop) returns map<json>|ai:Error {
        map<json> request = {
            model: self.modelType,
            messages: check toCohereMessages(messages),
            'stream: false,
            max_tokens: self.maxTokens
        };
        decimal? temperature = self.temperature;
        if temperature is decimal {
            request["temperature"] = temperature;
        }
        if stop is string && stop != "" {
            request["stop_sequences"] = [stop];
        }
        if tools.length() > 0 {
            request["tools"] = toCohereTools(tools);
            boolean? strictTools = self.strictTools;
            if strictTools is boolean {
                request["strict_tools"] = strictTools;
            }
        } else {
            SafetyMode? safetyMode = self.safetyMode;
            if safetyMode is SafetyMode {
                request["safety_mode"] = safetyMode;
            }
        }
        Thinking? thinking = self.thinking;
        if thinking is Thinking {
            request["thinking"] = toCohereThinking(thinking);
        }
        return request;
    }

    # Generates a value of the expected type from the given prompt.
    #
    # + prompt - The prompt to send
    # + td - The expected type of the result
    # + return - The generated value, or an `ai:Error`
    isolated remote function generate(ai:Prompt prompt, @display {label: "Expected type"} typedesc<anydata> td = <>)
            returns td|ai:Error = @java:Method {
        'class: "io.ballerina.lib.ai.cohere.Generator"
    } external;
}

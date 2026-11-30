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

# Cohere text embeddings for knowledge bases and semantic search.
@display {label: "Cohere Embedding Provider"}
public distinct isolated client class EmbeddingProvider {
    *ai:EmbeddingProvider;
    private final http:Client httpClient;
    private final string serviceUrl;
    private final string modelType;
    private final InputType? inputType;
    private final EmbeddingType embeddingType;
    private final int? outputDimension;
    private final TruncateMode truncate;
    private final int? maxTokens;

    # Initializes the Cohere embedding provider with the given connection configuration.
    #
    # + apiKey - The Cohere API key; may be empty only with a custom `serviceUrl`
    # + modelType - The Cohere embedding model name, or any Cohere model ID
    # + serviceUrl - The base URL of the Cohere API or a private deployment
    # + inputType - Input type for every call. Unset: query for `embed`, document for `batchEmbed`
    # + embeddingType - Embedding value type, `FLOAT` by default. `INT8` and `UINT8` values are returned as floats
    # + outputDimension - Vector size for models that support it. Unset: model default
    # + truncate - How over-long inputs are handled, `END` by default
    # + maxTokens - Maximum tokens embedded per input; at least 1. Unset: model limit
    # + connectionConfig - Additional HTTP connection configuration
    # + return - `nil` on successful initialization; otherwise, returns an `ai:Error`
    public isolated function init(@display {label: "Authentication"} string apiKey,
            @display {label: "Embedding Model Type"} COHERE_EMBEDDING_MODEL_NAMES|string modelType,
            @display {label: "Service URL"} string serviceUrl = DEFAULT_COHERE_SERVICE_URL,
            @display {label: "Input Type"} InputType? inputType = (),
            @display {label: "Embedding Type"} EmbeddingType embeddingType = FLOAT,
            @display {label: "Output Dimension"} int? outputDimension = (),
            @display {label: "Truncate"} TruncateMode truncate = END,
            @display {label: "Maximum Tokens per Input"} int? maxTokens = (),
            @display {label: "Connection Configuration"} *ConnectionConfig connectionConfig) returns ai:Error? {
        string model = modelType;
        if model.trim() == "" {
            return error ai:Error("'modelType' must not be empty.");
        }
        check validateOutputDimension(model, outputDimension);
        check validateMaxTokens(maxTokens);
        string url = check validateConnection(serviceUrl, apiKey);
        http:Client|error httpClient = new (url, toHttpClientConfig(connectionConfig, apiKey));
        if httpClient is error {
            return error ai:Error("Failed to initialize the Cohere embedding provider", httpClient);
        }
        self.httpClient = httpClient;
        self.serviceUrl = url;
        self.modelType = model;
        self.inputType = inputType;
        self.embeddingType = embeddingType;
        self.outputDimension = outputDimension;
        self.truncate = truncate;
        self.maxTokens = maxTokens;
    }

    # Converts the given chunk into a vector embedding.
    #
    # + chunk - The chunk to convert; must be an `ai:TextChunk` or `ai:TextDocument`
    # + return - The embedding vector, or an `ai:Error`
    isolated remote function embed(ai:Chunk chunk) returns ai:Embedding|ai:Error {
        ai:Embedding[] embeddings = check self.generateEmbeddings([chunk], self.inputType ?: SEARCH_QUERY);
        return embeddings[0];
    }

    # Converts a batch of chunks into vector embeddings, preserving input order.
    #
    # + chunks - The chunks to convert; each must be an `ai:TextChunk` or `ai:TextDocument`
    # + return - The embeddings in input order, or an `ai:Error`
    isolated remote function batchEmbed(ai:Chunk[] chunks) returns ai:Embedding[]|ai:Error {
        return self.generateEmbeddings(chunks, self.inputType ?: SEARCH_DOCUMENT);
    }

    private isolated function generateEmbeddings(ai:Chunk[] chunks, InputType inputType)
            returns ai:Embedding[]|ai:Error {
        observe:EmbeddingSpan span = observe:createEmbeddingSpan(self.modelType);
        span.addProvider(PROVIDER_NAME);
        string[]|ai:Error texts = toTexts(chunks);
        if texts is ai:Error {
            span.close(texts);
            return texts;
        }
        span.addInputContent(texts);

        ai:Embedding[] embeddings = [];
        int? totalTokens = ();
        // Windows are sent one after another; the first failure aborts the batch.
        foreach [int, int] [startIndex, endIndex] in toWindows(texts.length()) {
            json|ai:Error payload = self.sendRequest(texts.slice(startIndex, endIndex), inputType);
            if payload is ai:Error {
                span.close(payload);
                return payload;
            }
            ai:Vector[]|ai:Error vectors = toVectors(payload, self.embeddingType, endIndex - startIndex);
            if vectors is ai:Error {
                span.close(vectors);
                return vectors;
            }
            embeddings.push(...vectors);
            totalTokens = addInputTokens(totalTokens, payload);
        }
        if totalTokens is int {
            span.addInputTokenCount(totalTokens);
        }
        span.addResponseModel(self.modelType);
        span.close();
        return embeddings;
    }

    private isolated function sendRequest(string[] texts, InputType inputType) returns json|ai:Error {
        EmbedRequest request = {
            model: self.modelType,
            texts,
            input_type: inputType,
            embedding_types: [self.embeddingType],
            truncate: self.truncate
        };
        int? outputDimension = self.outputDimension;
        if outputDimension is int {
            request.output_dimension = outputDimension;
        }
        int? maxTokens = self.maxTokens;
        if maxTokens is int {
            request.max_tokens = maxTokens;
        }
        return postJson(self.httpClient, EMBED_PATH, request, self.serviceUrl);
    }
}

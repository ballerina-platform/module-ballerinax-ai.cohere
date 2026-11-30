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

final readonly & int[] V5_OUTPUT_DIMENSIONS = [256, 512, 768, 1024, 1536, 2048];
final readonly & int[] V4_OUTPUT_DIMENSIONS = [256, 512, 1024, 1536];

# Checks the output dimension against the dimensions the model supports.
#
# + model - The embedding model name
# + outputDimension - The requested output dimension
# + return - `()` when valid; otherwise, an `ai:Error`
isolated function validateOutputDimension(string model, int? outputDimension) returns ai:Error? {
    if outputDimension is () {
        return;
    }
    int[]? supported = ();
    if model == EMBED_V5_0_PRO || model == EMBED_V5_0_FAST {
        supported = V5_OUTPUT_DIMENSIONS;
    } else if model == EMBED_V4_0 {
        supported = V4_OUTPUT_DIMENSIONS;
    } else if model is COHERE_EMBEDDING_MODEL_NAMES {
        return error ai:Error(string `'outputDimension' is not supported by the '${model}' model.`);
    }
    if supported is () {
        if outputDimension < 1 {
            return error ai:Error(string `'outputDimension' must be at least 1, but was ${outputDimension}.`);
        }
        return;
    }
    if supported.indexOf(outputDimension) is () {
        return error ai:Error(string `'outputDimension' ${outputDimension} is not supported by the '${model}' `
            + string `model; supported values: ${string:'join(", ", ...supported.map(d => d.toString()))}.`);
    }
}

# Checks that the maximum tokens per input is at least 1.
#
# + maxTokens - The requested maximum tokens per input
# + return - `()` when valid; otherwise, an `ai:Error`
isolated function validateMaxTokens(int? maxTokens) returns ai:Error? {
    if maxTokens is int && maxTokens < 1 {
        return error ai:Error(string `'maxTokens' must be at least 1, but was ${maxTokens}.`);
    }
}

# Extracts the texts of the chunks; only text chunks and text documents are supported.
#
# + chunks - The chunks to embed
# + return - The chunk contents in order, or an `ai:Error`
isolated function toTexts(ai:Chunk[] chunks) returns string[]|ai:Error {
    string[] texts = [];
    foreach ai:Chunk chunk in chunks {
        if chunk !is ai:TextChunk|ai:TextDocument {
            return error ai:Error(UNSUPPORTED_CHUNK_MESSAGE);
        }
        texts.push(chunk.content);
    }
    return texts;
}

# Splits `count` inputs into consecutive `[start, end)` windows of at most `MAX_TEXTS_PER_REQUEST`.
#
# + count - The number of inputs
# + return - The windows in order
isolated function toWindows(int count) returns [int, int][] {
    [int, int][] windows = [];
    int startIndex = 0;
    while startIndex < count {
        int endIndex = int:min(startIndex + MAX_TEXTS_PER_REQUEST, count);
        windows.push([startIndex, endIndex]);
        startIndex = endIndex;
    }
    return windows;
}

# Reads the vectors of the requested embedding type from an embed response.
#
# + payload - The response body
# + embeddingType - The requested embedding type
# + expected - The number of texts sent
# + return - The vectors in order, or an `ai:LlmInvalidResponseError`
isolated function toVectors(json payload, EmbeddingType embeddingType, int expected)
        returns ai:Vector[]|ai:LlmInvalidResponseError {
    json embeddings = payload is map<json> ? payload["embeddings"] : ();
    if embeddings !is map<json> {
        return error ai:LlmInvalidResponseError("The Cohere embed response has no 'embeddings' object.");
    }
    json vectors = embeddings[embeddingType];
    if vectors !is json[] {
        return error ai:LlmInvalidResponseError(
            string `The Cohere embed response has no '${embeddingType}' embeddings.`);
    }
    if vectors.length() != expected {
        return error ai:LlmInvalidResponseError(
            string `The Cohere embed response has ${vectors.length()} embeddings for ${expected} texts.`);
    }
    ai:Vector[] result = [];
    foreach json vector in vectors {
        if vector !is json[] {
            return error ai:LlmInvalidResponseError("The Cohere embed response has an embedding that is not an array.");
        }
        float[] values = [];
        foreach json value in vector {
            float? number = toFloat(value);
            if number is () {
                return error ai:LlmInvalidResponseError(
                    "The Cohere embed response has an embedding with a non-numeric value.");
            }
            values.push(number);
        }
        result.push(values);
    }
    return result;
}

# Reads the billed input tokens of an embed response, falling back to the counted tokens.
#
# + payload - The response body
# + return - The input token count, or `()` when the response has none
isolated function inputTokens(json payload) returns int? {
    json meta = payload is map<json> ? payload["meta"] : ();
    if meta !is map<json> {
        return ();
    }
    foreach string key in ["billed_units", "tokens"] {
        json units = meta[key];
        if units is map<json> {
            float? tokens = toFloat(units["input_tokens"]);
            if tokens is float {
                return <int>tokens;
            }
        }
    }
    return ();
}

# Adds the input tokens of an embed response to a running total.
#
# + total - The total so far, or `()` when no window reported tokens yet
# + payload - The response body
# + return - The new total, or `()` when no window reported tokens
isolated function addInputTokens(int? total, json payload) returns int? {
    int? tokens = inputTokens(payload);
    return tokens is int ? (total ?: 0) + tokens : total;
}

isolated function toFloat(json value) returns float? {
    if value is int|float|decimal {
        return <float>value;
    }
    return ();
}

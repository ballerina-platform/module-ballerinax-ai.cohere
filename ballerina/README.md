## Overview

Cohere provides large language models for chat, tool use, and retrieval, and embedding models for semantic search.

The Cohere connector provides a model provider (`ai:ModelProvider`) and an embedding provider (`ai:EmbeddingProvider`) built on the Cohere v2 Chat and Embed APIs.

### Key Features

- Chat, tool calling and agents with the Command models
- Typed output from `generate` for records, arrays, primitives and unions
- Text embeddings for knowledge bases and semantic search, batched automatically
- Works with the Cohere API or a private Cohere deployment

## Prerequisites

- Create a [Cohere account](https://dashboard.cohere.com/welcome/register).
- Create an API key in the [Cohere dashboard](https://dashboard.cohere.com/api-keys).

## Quickstart

To use the `ai.cohere` module in your Ballerina application, update the `.bal` file as follows:

### Step 1: Import the module

```ballerina
import ballerina/ai;
import ballerinax/ai.cohere;
```

### Step 2: Initialize the providers

```ballerina
configurable string cohereApiKey = ?;

final ai:ModelProvider cohereModel = check new cohere:ModelProvider(cohereApiKey, cohere:COMMAND_A_03_2025);
final ai:EmbeddingProvider cohereEmbeddings = check new cohere:EmbeddingProvider(cohereApiKey, cohere:EMBED_V5_0_PRO);
```

Set the key in `Config.toml`:

```toml
cohereApiKey = "<COHERE_API_KEY>"
```

### Step 3: Invoke chat completion

```ballerina
ai:ChatMessage[] chatMessages = [{role: ai:USER, content: "Why is the sky blue?"}];
ai:ChatAssistantMessage response = check cohereModel->chat(chatMessages);
chatMessages.push(response);
```

### Step 4: Generate typed output

```ballerina
type Review record {|
    string sentiment;
    int score;
|};

string text = "Great product, arrived on time.";
Review review = check cohereModel->generate(`Rate this review: ${text}`);
```

### Step 5: Embed text

```ballerina
ai:Embedding vector = check cohereEmbeddings->embed({content: "What is our refund policy?", 'type: "text-chunk"});
```

### Step 6: Run the Ballerina application

```bash
bal run
```

## Model provider parameters

| Parameter | Type | Default | Description |
|---|---|---|---|
| `apiKey` | `string` | (required) | The Cohere API key. May be empty only with a custom `serviceUrl`. |
| `modelType` | `COHERE_MODEL_NAMES\|string` | Required | A `cohere:COMMAND_*` constant or any Cohere model ID. |
| `serviceUrl` | `string` | `"https://api.cohere.com"` | The base URL of the Cohere API or a private deployment. |
| `maxTokens` | `int` | `4096` | Maximum output tokens per response; at least 1. |
| `temperature` | `decimal?` | `()` | Sampling temperature; 0 or more. Unset: the model default. |
| `safetyMode` | `SafetyMode?` | `()` | `CONTEXTUAL`, `STRICT` or `OFF`. Unset: Cohere uses `CONTEXTUAL`. Not sent with tools (see Notes). |
| `thinking` | `Thinking?` | `()` | Reasoning on or off (`ENABLED`, `DISABLED`) with an optional `tokenBudget` (at least 1). Unset: the model default. |
| `strictTools` | `boolean?` | `()` | Forces tool calls to follow the tool schemas. Sent only with tools. Unset: the Cohere default. |
| `connectionConfig` | `ConnectionConfig` | | HTTP settings such as `timeout` (60 seconds by default), `retryConfig`, `proxy` and `secureSocket`, passed as named arguments. |

## Embedding provider parameters

| Parameter | Type | Default | Description |
|---|---|---|---|
| `apiKey` | `string` | (required) | The Cohere API key. May be empty only with a custom `serviceUrl`. |
| `modelType` | `COHERE_EMBEDDING_MODEL_NAMES\|string` | Required | A `cohere:EMBED_*` constant or any Cohere model ID. |
| `serviceUrl` | `string` | `"https://api.cohere.com"` | The base URL of the Cohere API or a private deployment. |
| `inputType` | `InputType?` | `()` | `SEARCH_DOCUMENT`, `SEARCH_QUERY`, `CLASSIFICATION` or `CLUSTERING` for every call. Unset: `SEARCH_QUERY` for `embed()` and `SEARCH_DOCUMENT` for `batchEmbed()`. |
| `embeddingType` | `EmbeddingType` | `FLOAT` | `FLOAT`, `INT8` or `UINT8`. Integer values are returned as floats. |
| `outputDimension` | `int?` | `()` | Vector size. `embed-v5.0-*`: 256 to 2048. `embed-v4.0`: 256, 512, 1024 or 1536. Not supported by v3 models. Unset: the model default. |
| `truncate` | `TruncateMode` | `END` | How over-long inputs are handled: `NONE` (error), `START` or `END`. |
| `maxTokens` | `int?` | `()` | Maximum tokens embedded per input; at least 1. Unset: the model limit. |
| `connectionConfig` | `ConnectionConfig` | | HTTP settings, passed as named arguments. |

The unset `inputType` matches how `ai:VectorKnowledgeBase` uses the provider: documents are ingested with `batchEmbed()` and queries are embedded with `embed()`. If you ingest documents one at a time with `embed()`, set `inputType = cohere:SEARCH_DOCUMENT`.

`batchEmbed()` sends up to 96 texts per request and returns the vectors in input order.

## Private deployments

To use a private Cohere deployment, set `serviceUrl` to its base URL. If the deployment does not need a key, pass an empty `apiKey`, and no `Authorization` header is sent:

```ballerina
final ai:ModelProvider privateModel = check new cohere:ModelProvider("", cohere:COMMAND_A_03_2025,
        serviceUrl = "https://cohere.internal.example.com");
final ai:EmbeddingProvider privateEmbeddings = check new cohere:EmbeddingProvider("", cohere:EMBED_V4_0,
        serviceUrl = "https://cohere.internal.example.com");
```

An empty `apiKey` with the default `serviceUrl` is rejected when the provider is created.

## Notes

- **`SafetyMode` `OFF` is rejected by `command-r7b-12-2024` and newer models.** Use `CONTEXTUAL` or `STRICT` with those models.
- **Reasoning models need a larger `maxTokens` and `timeout`.** `command-a-reasoning-08-2025` and `command-a-plus-05-2026` reason by default, and the reasoning counts toward `maxTokens`. If the limit is reached before any answer, an `ai:LlmInvalidResponseError` is returned. Raise `maxTokens`, and raise `timeout` because long reasoning can take more than 60 seconds:

  ```ballerina
  final ai:ModelProvider reasoningModel = check new cohere:ModelProvider(cohereApiKey,
          cohere:COMMAND_A_REASONING_08_2025, maxTokens = 32000, timeout = 300,
          thinking = {'type: cohere:ENABLED, tokenBudget: 16000});
  ```

- **Any model ID can be passed as a string**, so a model released after this module still works.
- **How `generate` gets typed values depends on the model.** A `string` target is plain text on every model. For other targets:

  | Models | Method |
  | --- | --- |
  | `command-a-03-2025`, `command-a-translate-08-2025`, and any other model ID | A `getResults` tool call with `tool_choice` set to required |
  | `command-a-plus-*`, `command-a-reasoning-*` | A `getResults` tool call without `tool_choice`, because these models reject it, plus an instruction to call the tool |
  | `command-r`, `command-r-*`, `command-a-vision-*` | `response_format` with the JSON schema, because these models have no `tool_choice` or no tool use |
  | `command-r7b-*` | `response_format` with the JSON schema, because in tool calls it fills empty nilable fields with words such as "None" |

  Citations and reasoning content are not returned.
- **`safetyMode` cannot be combined with tools.** It is left out of `chat` requests with tools, so it has no effect on an `ai:Agent` that has tools, and out of `generate` requests that use a `getResults` tool. It is sent with `generate` on the `response_format` models above.
- **`responseLimits` body-size limits apply only over HTTP/1.1.** With the default `httpVersion` (`HTTP_2_0`), `maxEntityBodySize` is not enforced by the HTTP client; set `httpVersion = http:HTTP_1_1` if you need it.
- Streaming is not supported yet.

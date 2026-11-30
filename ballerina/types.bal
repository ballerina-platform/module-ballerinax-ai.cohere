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

import ballerina/http;

# Cohere chat models.
public enum COHERE_MODEL_NAMES {
    COMMAND_A_PLUS_05_2026 = "command-a-plus-05-2026",
    COMMAND_A_03_2025 = "command-a-03-2025",
    COMMAND_A_REASONING_08_2025 = "command-a-reasoning-08-2025",
    COMMAND_A_VISION_07_2025 = "command-a-vision-07-2025",
    COMMAND_A_TRANSLATE_08_2025 = "command-a-translate-08-2025",
    COMMAND_R7B_12_2024 = "command-r7b-12-2024",
    COMMAND_R_PLUS_08_2024 = "command-r-plus-08-2024",
    COMMAND_R_08_2024 = "command-r-08-2024"
}

# Cohere text embedding models.
public enum COHERE_EMBEDDING_MODEL_NAMES {
    EMBED_V5_0_PRO = "embed-v5.0-pro",
    EMBED_V5_0_FAST = "embed-v5.0-fast",
    EMBED_V4_0 = "embed-v4.0",
    EMBED_ENGLISH_V3_0 = "embed-english-v3.0",
    EMBED_MULTILINGUAL_V3_0 = "embed-multilingual-v3.0",
    EMBED_ENGLISH_LIGHT_V3_0 = "embed-english-light-v3.0",
    EMBED_MULTILINGUAL_LIGHT_V3_0 = "embed-multilingual-light-v3.0"
}

# Safety instruction mode added to chat requests.
public enum SafetyMode {
    # Safety instructions that keep the model in context
    CONTEXTUAL = "CONTEXTUAL",
    # Strict safety instructions that avoid all sensitive topics
    STRICT = "STRICT",
    # No safety instructions; rejected by command-r7b-12-2024 and newer models
    OFF = "OFF"
}

# Whether reasoning is used by reasoning models.
public enum ThinkingType {
    # Reasoning on
    ENABLED = "enabled",
    # Reasoning off
    DISABLED = "disabled"
}

# Reasoning settings for reasoning models.
public type Thinking record {|
    # Reasoning on or off
    ThinkingType 'type;
    # Maximum tokens used for reasoning; at least 1. Unset: no limit
    int tokenBudget?;
|};

# How the embedded text is used.
public enum InputType {
    # Documents stored for search
    SEARCH_DOCUMENT = "search_document",
    # Search queries
    SEARCH_QUERY = "search_query",
    # Text passed to a classifier
    CLASSIFICATION = "classification",
    # Text grouped by a clustering algorithm
    CLUSTERING = "clustering"
}

# Value type of the returned embeddings.
public enum EmbeddingType {
    # 32-bit floats
    FLOAT = "float",
    # Signed 8-bit integers, returned as floats
    INT8 = "int8",
    # Unsigned 8-bit integers, returned as floats
    UINT8 = "uint8"
}

# How inputs longer than the model limit are handled.
public enum TruncateMode {
    # Return an error for over-long inputs
    NONE = "NONE",
    # Drop tokens from the start of the input
    START = "START",
    # Drop tokens from the end of the input
    END = "END"
}

# Additional HTTP connection configuration for the Cohere API.
@display {label: "Connection Configuration"}
public type ConnectionConfig record {|

    # The HTTP version understood by the client
    @display {label: "HTTP Version"}
    http:HttpVersion httpVersion = http:HTTP_2_0;

    # Configurations related to HTTP/1.x protocol
    @display {label: "HTTP1 Settings"}
    http:ClientHttp1Settings http1Settings?;

    # Configurations related to HTTP/2 protocol
    @display {label: "HTTP2 Settings"}
    http:ClientHttp2Settings http2Settings?;

    # The maximum time to wait (in seconds) for a response before closing the connection
    @display {label: "Timeout"}
    decimal timeout = 60;

    # The choice of setting `forwarded`/`x-forwarded` header
    @display {label: "Forwarded"}
    string forwarded = "disable";

    # Configurations associated with request pooling
    @display {label: "Pool Configuration"}
    http:PoolConfiguration poolConfig?;

    # HTTP caching related configurations
    @display {label: "Cache Configuration"}
    http:CacheConfig cache?;

    # Specifies the way of handling compression (`accept-encoding`) header
    @display {label: "Compression"}
    http:Compression compression = http:COMPRESSION_AUTO;

    # Configurations associated with the behaviour of the Circuit Breaker
    @display {label: "Circuit Breaker Configuration"}
    http:CircuitBreakerConfig circuitBreaker?;

    # Configurations associated with retrying
    @display {label: "Retry Configuration"}
    http:RetryConfig retryConfig?;

    # Configurations associated with inbound response size limits
    @display {label: "Response Limit Configuration"}
    http:ResponseLimitConfigs responseLimits?;

    # SSL/TLS-related options
    @display {label: "Secure Socket Configuration"}
    http:ClientSecureSocket secureSocket?;

    # Proxy server related options
    @display {label: "Proxy Configuration"}
    http:ProxyConfig proxy?;

    # Enables the inbound payload validation functionality which provided by the constraint package. Enabled by default
    @display {label: "Payload Validation"}
    boolean validation = true;
|};

type EmbedRequest record {|
    string model;
    string[] texts;
    InputType input_type;
    EmbeddingType[] embedding_types;
    int output_dimension?;
    TruncateMode truncate;
    int max_tokens?;
|};

// The detail of an error returned for a non-2xx response; `body` is the full raw response body.
type HttpErrorDetail record {|
    int statusCode;
    string body;
|};

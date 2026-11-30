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

# The default base URL of the Cohere API.
public const DEFAULT_COHERE_SERVICE_URL = "https://api.cohere.com";

const DEFAULT_MAX_TOKEN_COUNT = 4096;

const PROVIDER_NAME = "cohere";
const EMBED_PATH = "/v2/embed";
const CHAT_PATH = "/v2/chat";
const ERROR_FINISH_REASON = "ERROR";
const TIMEOUT_FINISH_REASON = "TIMEOUT";
const MAX_TOKENS_FINISH_REASON = "MAX_TOKENS";
const GET_RESULTS_TOOL = "getResults";
const GET_RESULTS_TOOL_DESCRIPTION = "Tool to call with the response from a large language model (LLM) for a user prompt.";
const GET_RESULTS_TOOL_INSTRUCTION = "You must call the getResults tool with your answer.";
const RESULT_KEY = "result";
const NULLABLE_KEY = "nullable";
const PROPERTIES_KEY = "properties";
const REQUIRED_KEY = "required";
const ITEMS_KEY = "items";
const TYPE_KEY = "type";
const ENUM_KEY = "enum";
const ANY_OF_KEY = "anyOf";
const ONE_OF_KEY = "oneOf";
const NULL_TYPE = "null";
const OBJECT_TYPE = "object";
final readonly & string[] SCHEMA_LIST_KEYS = [ANY_OF_KEY, ONE_OF_KEY, "allOf"];
const MAX_TEXTS_PER_REQUEST = 96;
const MAX_ERROR_MESSAGE_LENGTH = 500;
const UNSUPPORTED_CHUNK_MESSAGE = "Unsupported chunk type. Expected elements of type 'ai:TextChunk|ai:TextDocument'.";

// An http or https URL with a host (name, IPv4 or bracketed IPv6) and optional port and path.
final string:RegExp SERVICE_URL_PATTERN = re `(?i:https?)://(\[[0-9A-Fa-f:.]+\]|[^\s/?#:@\[\]]+)(:\d{1,5})?([/?#]\S*)?`;

// Rate limits, client-closed requests and the server errors that are worth retrying.
final int[] & readonly TRANSIENT_STATUS_CODES = [429, 499, 500, 502, 503, 504];

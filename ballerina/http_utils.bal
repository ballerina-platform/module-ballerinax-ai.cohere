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

# Sends a JSON POST request and returns the parsed body of a successful response.
#
# + httpClient - The client bound to the service URL
# + path - The request path
# + request - The request body
# + serviceUrl - The service URL, used in error messages
# + return - The response body, or an `ai:Error`
isolated function postJson(http:Client httpClient, string path, anydata request, string serviceUrl)
        returns json|ai:Error {
    http:Response|http:ClientError response = httpClient->post(path, request);
    if response is http:ClientError {
        return error ai:LlmConnectionError(
            string `Failed to reach the Cohere API at '${serviceUrl}': ${response.message()}`, response);
    }
    string|http:ClientError text = response.getTextPayload();
    string body = text is string ? text : "";
    if response.statusCode < 200 || response.statusCode >= 300 {
        return toHttpError(response.statusCode, body, serviceUrl);
    }
    json|error payload = body.fromJsonString();
    if payload is error {
        return error ai:LlmInvalidResponseError("The Cohere API returned a response that is not valid JSON", payload);
    }
    return payload;
}

# Maps a non-2xx response to an `ai:LlmConnectionError` (transient statuses) or an `ai:LlmError`.
#
# + statusCode - The response status code
# + body - The raw response body
# + serviceUrl - The service URL, used in the 401 hint
# + return - The mapped error, with an `HttpErrorDetail` detail
isolated function toHttpError(int statusCode, string body, string serviceUrl) returns ai:LlmError {
    string message = string `Cohere API request failed with status ${statusCode}: ${errorMessage(body)}`;
    if statusCode == http:STATUS_UNAUTHORIZED {
        message += string `; check the API key for ${serviceUrl}`;
    }
    if TRANSIENT_STATUS_CODES.indexOf(statusCode) !is () {
        return error ai:LlmConnectionError(message, statusCode = statusCode, body = body);
    }
    return error ai:LlmError(message, statusCode = statusCode, body = body);
}

# Extracts the message of an error body: its `message` string, else the truncated raw text.
#
# + body - The raw response body
# + return - The message
isolated function errorMessage(string body) returns string {
    json|error parsed = body.fromJsonString();
    if parsed is map<json> && parsed["message"] is string {
        return <string>parsed["message"];
    }
    if body.trim() == "" {
        return "no response body";
    }
    return body.length() > MAX_ERROR_MESSAGE_LENGTH ? body.substring(0, MAX_ERROR_MESSAGE_LENGTH) : body;
}

# Normalises and validates the service URL and API key given at init.
#
# + serviceUrl - The service URL given at init
# + apiKey - The Cohere API key given at init
# + return - The service URL without its trailing `/`, or an `ai:Error`
isolated function validateConnection(string serviceUrl, string apiKey) returns string|ai:Error {
    string url = serviceUrl.endsWith("/") ? serviceUrl.substring(0, serviceUrl.length() - 1) : serviceUrl;
    if !SERVICE_URL_PATTERN.isFullMatch(url) {
        return error ai:Error(
            string `Invalid 'serviceUrl' '${serviceUrl}'. Expected an http or https URL with a host.`);
    }
    if apiKey.trim() == "" && url.toLowerAscii() == DEFAULT_COHERE_SERVICE_URL {
        return error ai:Error("'apiKey' must not be empty when using the Cohere API service URL.");
    }
    return url;
}

# Builds the HTTP client configuration; a blank `apiKey` (private deployments) adds no bearer token.
#
# + config - The connection configuration given at init
# + apiKey - The Cohere API key
# + return - The HTTP client configuration
isolated function toHttpClientConfig(ConnectionConfig config, string apiKey) returns http:ClientConfiguration {
    http:ClientConfiguration clientConfig = {
        httpVersion: config.httpVersion,
        timeout: config.timeout,
        forwarded: config.forwarded,
        poolConfig: config?.poolConfig,
        compression: config.compression,
        circuitBreaker: config?.circuitBreaker,
        retryConfig: config?.retryConfig,
        secureSocket: config?.secureSocket,
        proxy: config?.proxy,
        validation: config.validation
    };
    if apiKey.trim().length() > 0 {
        clientConfig.auth = {token: apiKey};
    }
    http:ClientHttp1Settings? http1Settings = config?.http1Settings;
    if http1Settings is http:ClientHttp1Settings {
        clientConfig.http1Settings = http1Settings;
    }
    http:ClientHttp2Settings? http2Settings = config?.http2Settings;
    if http2Settings is http:ClientHttp2Settings {
        clientConfig.http2Settings = http2Settings;
    }
    http:CacheConfig? cache = config?.cache;
    if cache is http:CacheConfig {
        clientConfig.cache = cache;
    }
    http:ResponseLimitConfigs? responseLimits = config?.responseLimits;
    if responseLimits is http:ResponseLimitConfigs {
        clientConfig.responseLimits = responseLimits;
    }
    return clientConfig;
}

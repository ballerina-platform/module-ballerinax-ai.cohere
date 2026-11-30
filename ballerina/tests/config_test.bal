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
import ballerina/test;

const CONFIG_API_KEY = "test-api-key-config";

@test:Config
function testConnectionConfigDefaults() {
    ConnectionConfig defaults = {};
    test:assertEquals(defaults.httpVersion, http:HTTP_2_0);
    test:assertEquals(defaults.timeout, 60d);
    test:assertEquals(defaults.forwarded, "disable");
    test:assertEquals(defaults.compression, http:COMPRESSION_AUTO);
    test:assertEquals(defaults.validation, true);
    test:assertEquals(defaults.keys().sort(), ["compression", "forwarded", "httpVersion", "timeout", "validation"]);

    http:ClientConfiguration config = toHttpClientConfig(defaults, CONFIG_API_KEY);
    test:assertEquals(config.auth, {token: CONFIG_API_KEY});
    test:assertEquals(config.httpVersion, http:HTTP_2_0);
    test:assertEquals(config.http1Settings, <http:ClientHttp1Settings>{});
    test:assertEquals(config.http2Settings, <http:ClientHttp2Settings>{});
    test:assertEquals(config.timeout, 60d);
    test:assertEquals(config.forwarded, "disable");
    test:assertEquals(config.poolConfig, ());
    test:assertEquals(config.cache, <http:CacheConfig>{});
    test:assertEquals(config.compression, http:COMPRESSION_AUTO);
    test:assertEquals(config.circuitBreaker, ());
    test:assertEquals(config.retryConfig, ());
    test:assertEquals(config.responseLimits, <http:ResponseLimitConfigs>{});
    test:assertEquals(config.secureSocket, ());
    test:assertEquals(config.proxy, ());
    test:assertEquals(config.validation, true);
}

@test:Config {
    dataProvider: connectionFields
}
function testConnectionConfigFieldIsCopied(ConnectionConfig connectionConfig, string fieldName, anydata expected) {
    map<any> config = toHttpClientConfig(connectionConfig, CONFIG_API_KEY);
    test:assertEquals(<anydata>config[fieldName], expected);
}

function connectionFields() returns map<[ConnectionConfig, string, anydata]> {
    http:ClientHttp1Settings http1Settings = {keepAlive: http:KEEPALIVE_NEVER, chunking: http:CHUNKING_NEVER};
    http:ClientHttp2Settings http2Settings = {http2PriorKnowledge: true, http2InitialWindowSize: 1000};
    http:PoolConfiguration poolConfig = {maxActiveConnections: 5};
    http:CacheConfig cache = {enabled: false};
    http:CircuitBreakerConfig circuitBreaker = {failureThreshold: 0.5, statusCodes: [503]};
    http:RetryConfig retryConfig = {count: 3, interval: 1, statusCodes: [429]};
    http:ResponseLimitConfigs responseLimits = {maxEntityBodySize: 1024};
    http:ClientSecureSocket secureSocket = {enable: false};
    http:ProxyConfig proxy = {host: "proxy.example.com", port: 3128};
    return {
        "httpVersion": [{httpVersion: http:HTTP_1_1}, "httpVersion", http:HTTP_1_1],
        "http1Settings": [{http1Settings}, "http1Settings", http1Settings],
        "http2Settings": [{http2Settings}, "http2Settings", http2Settings],
        "timeout": [{timeout: 5}, "timeout", 5d],
        "forwarded": [{forwarded: "enable"}, "forwarded", "enable"],
        "poolConfig": [{poolConfig}, "poolConfig", poolConfig],
        "cache": [{cache}, "cache", cache],
        "compression": [{compression: http:COMPRESSION_NEVER}, "compression", http:COMPRESSION_NEVER],
        "circuitBreaker": [{circuitBreaker}, "circuitBreaker", circuitBreaker],
        "retryConfig": [{retryConfig}, "retryConfig", retryConfig],
        "responseLimits": [{responseLimits}, "responseLimits", responseLimits],
        "secureSocket": [{secureSocket}, "secureSocket", secureSocket],
        "proxy": [{proxy}, "proxy", proxy],
        "validation": [{validation: false}, "validation", false]
    };
}

@test:Config {
    dataProvider: authValues
}
function testHttpClientConfigAuth(string auth, anydata expected) {
    http:ClientConfiguration config = toHttpClientConfig({}, auth);
    test:assertEquals(<anydata>config.auth, expected);
}

function authValues() returns map<[string, anydata]> => {
    "non-blank": [CONFIG_API_KEY, {token: CONFIG_API_KEY}],
    "empty": ["", ()],
    "whitespace": ["   ", ()]
};

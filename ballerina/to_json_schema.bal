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
import ballerina/jballerina.java;

// The compiler plugin attaches `@ai:JsonSchema` to the types used in `generate` calls; other
// types get a schema from the runtime type.
isolated function generateJsonSchemaForTypedescAsJson(typedesc<json> td) returns map<json>|ai:Error =>
    td.@ai:JsonSchema ?: check generateJsonSchemaForTypedescNative(td);

isolated function generateJsonSchemaForTypedescNative(typedesc<anydata> td) returns map<json>|ai:Error = @java:Method {
    'class: "io.ballerina.lib.ai.cohere.Native"
} external;

// Enums, string literal unions and `string:Char` are `typedesc<string>` too, but need a schema.
isolated function isPlainStringType(typedesc<anydata> td) returns boolean = @java:Method {
    'class: "io.ballerina.lib.ai.cohere.Native",
    name: "isPlainString"
} external;

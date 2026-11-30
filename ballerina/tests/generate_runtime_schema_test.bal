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

// Static `generate` targets, so they carry `@ai:JsonSchema`.
type RuntimeStaticPeople GenPerson[];

type RuntimeStaticTags string[];

// Never a static `generate` target, so no `@ai:JsonSchema` is attached.
type RuntimeOnlyProfile record {|
    string name;
    int age;
|};

function annotatedRecordTargets() returns map<[typedesc<json>]> => {
    "record": [GenPerson],
    "nested record": [GenProfile],
    "record in file without ai import": [NoImportReview]
};

@test:Config {dataProvider: annotatedRecordTargets}
function testRuntimeSchemaForRecordMatchesAnnotation(typedesc<json> td) returns error? {
    json annotated = td.@ai:JsonSchema;
    test:assertNotEquals(annotated, ());
    test:assertEquals(check generateJsonSchemaForTypedescNative(td), annotated);
}

@test:Config
function testStaticTargetsAreAnnotated() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-runtime-static", COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    RuntimeStaticPeople people = check provider->generate(`TOOL:getResults:{"result": [{"name": "A", "age": 1}]}`);
    test:assertEquals(people, [{name: "A", age: 1}]);
    RuntimeStaticTags tags = check provider->generate(`TOOL:getResults:{"result": ["a"]}`);
    test:assertEquals(tags, ["a"]);
}

function runtimeOnlyTargets() returns map<[typedesc<json>, typedesc<json>]> => {
    "record array": [GenPeople, RuntimeStaticPeople],
    "string array": [GenStrings, RuntimeStaticTags]
};

@test:Config {dataProvider: runtimeOnlyTargets}
function testRuntimeSchemaMatchesAnnotatedPath(typedesc<json> runtimeTd, typedesc<json> annotatedTd)
        returns error? {
    test:assertEquals(runtimeTd.@ai:JsonSchema, ());
    json annotated = annotatedTd.@ai:JsonSchema;
    test:assertNotEquals(annotated, ());

    map<json> runtimeSchema = check generateJsonSchemaForTypedescNative(runtimeTd);
    test:assertEquals(runtimeSchema, annotated);

    string marker = "test-api-key-generate-runtime-schema";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    anydata _ = check provider->generate(`TOOL:getResults:{"result": []}`, runtimeTd);
    map<json> body = check chatBody(marker);
    json[] tools = check body["tools"].ensureType();
    test:assertEquals(check tools[0].'function.parameters, {
                                                               "type": "object",
                                                               "properties": {"result": annotated},
                                                               "required": ["result"]
                                                           });
}

@test:Config
function testRuntimeOnlyRecordWithoutAnnotationIsRejected() returns error? {
    test:assertEquals(RuntimeOnlyProfile.@ai:JsonSchema, ());
    string marker = "test-api-key-generate-runtime-unannotated";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    typedesc<anydata> td = RuntimeOnlyProfile;
    anydata|ai:Error result = provider->generate(`TOOL:getResults:{"name": "Eve", "age": 3}`, td);
    if result !is ai:Error {
        test:assertFail("expected an ai:Error for a record without a schema");
    }
    test:assertEquals(result.message(), "Runtime schema generation is not yet supported for type: RuntimeOnlyProfile");
    test:assertEquals(getCapturedRequests(marker).length(), 0);
}

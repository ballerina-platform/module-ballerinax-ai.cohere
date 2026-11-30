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

import ballerina/test;

type NoImportReview record {|
    string summary;
    int rating;
    string[] tags?;
|};

final map<json> & readonly NO_IMPORT_REVIEW_SCHEMA = {
    "type": "object",
    "required": ["rating", "summary"],
    "properties": {
        "summary": {"type": "string"},
        "rating": {"type": "integer", "format": "int64"},
        "tags": {"type": "array", "items": {"type": "string"}}
    }
};

@test:Config
function testGenerateMethodUsageInFileWithoutAiImport() returns error? {
    string marker = "test-api-key-generate-no-ai-import";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    NoImportReview review = check provider->generate(
        `TOOL:getResults:{"summary": "Clear and short.", "rating": 8, "tags": ["ballerina"]}`);
    test:assertEquals(review, {summary: "Clear and short.", rating: 8, tags: ["ballerina"]});

    map<json> body = check chatBody(marker);
    json[] tools = check body["tools"].ensureType();
    test:assertEquals(tools.length(), 1);
    test:assertEquals(check tools[0].'function.name, "getResults");
    test:assertEquals(check tools[0].'function.parameters, NO_IMPORT_REVIEW_SCHEMA);
    test:assertEquals(body["tool_choice"], "REQUIRED");
}

@test:Config
function testGenerateWrappedTargetInFileWithoutAiImport() returns error? {
    string marker = "test-api-key-generate-no-ai-import-wrapped";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_A_03_2025, serviceUrl = MOCK_SERVICE_URL);
    int rating = check provider->generate(`TOOL:getResults:{"result": 9}`);
    test:assertEquals(rating, 9);
    map<json> body = check chatBody(marker);
    json[] tools = check body["tools"].ensureType();
    test:assertEquals(check tools[0].'function.parameters, {
                                                               "type": "object",
                                                               "properties": {"result": {"type": "integer"}},
                                                               "required": ["result"]
                                                           });
}

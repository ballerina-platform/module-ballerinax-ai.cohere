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

const GEN_TOOL_DESCRIPTION = "Tool to call with the response from a large language model (LLM) for a user prompt.";
const GEN_PERSON_ARGUMENTS = "TOOL:getResults:{\"name\": \"Alice\", \"age\": 30}";

final json[] & readonly GEN_PERSON_TOOLS = [
    {
        'type: "function",
        'function: {name: "getResults", description: GEN_TOOL_DESCRIPTION, parameters: GEN_PERSON_SCHEMA}
    }
];

function modelsWithAutoTool() returns map<[string]> => {
    "command-a-plus-05-2026": [COMMAND_A_PLUS_05_2026],
    "command-a-reasoning-08-2025": [COMMAND_A_REASONING_08_2025],
    "future command-a-plus": ["command-a-plus-01-2027"],
    "future command-a-reasoning": ["command-a-reasoning-01-2027"]
};

@test:Config {dataProvider: modelsWithAutoTool}
function testGenerateAutoToolAddsInstruction(string modelType) returns error? {
    string marker = "test-api-key-generate-auto-tool";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, modelType, serviceUrl = MOCK_SERVICE_URL);
    GenPerson person = check provider->generate(`${GEN_PERSON_ARGUMENTS}`);
    test:assertEquals(person, {name: "Alice", age: 30});
    map<json> body = check chatBody(marker);
    test:assertEquals(body, {
                                model: modelType,
                                messages: [
                                    {role: "system", content: "You must call the getResults tool with your answer."},
                                    {role: "user", content: GEN_PERSON_ARGUMENTS}
                                ],
                                'stream: false,
                                max_tokens: 4096,
                                tools: GEN_PERSON_TOOLS
                            });
    test:assertFalse(body.hasKey("tool_choice"));
}

function modelsWithResponseFormat() returns map<[string]> => {
    "command-r-08-2024": [COMMAND_R_08_2024],
    "command-r-plus-08-2024": [COMMAND_R_PLUS_08_2024],
    "command-r-03-2024": ["command-r-03-2024"],
    "command-r-plus-04-2024": ["command-r-plus-04-2024"],
    "command-r": ["command-r"],
    "command-r-plus": ["command-r-plus"],
    "command-a-vision-07-2025": [COMMAND_A_VISION_07_2025],
    "future command-a-vision": ["command-a-vision-01-2027"],
    "command-r7b-12-2024": [COMMAND_R7B_12_2024],
    "future command-r7b": ["command-r7b-arabic-02-2025"]
};

const GEN_PERSON_JSON = "TEXT:{\"name\": \"Alice\", \"age\": 30}";

@test:Config {dataProvider: modelsWithResponseFormat}
function testGenerateUsesResponseFormat(string modelType) returns error? {
    string marker = "test-api-key-generate-response-format";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, modelType, serviceUrl = MOCK_SERVICE_URL);
    GenPerson person = check provider->generate(`${GEN_PERSON_JSON}`);
    test:assertEquals(person, {name: "Alice", age: 30});
    test:assertEquals(check chatBody(marker), {
                                                  model: modelType,
                                                  messages: [{role: "user", content: GEN_PERSON_JSON}],
                                                  'stream: false,
                                                  max_tokens: 4096,
                                                  response_format: {
                                                      'type: "json_object",
                                                      json_schema: {
                                                          "type": "object",
                                                          "required": ["name", "age"],
                                                          "properties": {
                                                              "name": {"type": "string"},
                                                              "age": {"type": "integer", "format": "int64"}
                                                          }
                                                      }
                                                  }
                                              });
}

@test:Config
function testGenerateResponseFormatWrapsScalars() returns error? {
    string marker = "test-api-key-generate-response-format-int";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_R_08_2024, serviceUrl = MOCK_SERVICE_URL);
    int count = check provider->generate(`TEXT:{"result": 42}`);
    test:assertEquals(count, 42);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["response_format"], {
                                                   'type: "json_object",
                                                   json_schema: {'type: "object", properties: {result: {'type: "integer"}}, required: ["result"]}
                                               });
}

@test:Config
function testGenerateResponseFormatSendsSafetyMode() returns error? {
    string marker = "test-api-key-generate-response-format-safety";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_R_08_2024, serviceUrl = MOCK_SERVICE_URL, safetyMode = STRICT);
    GenPerson _ = check provider->generate(`${GEN_PERSON_JSON}`);
    map<json> body = check chatBody(marker);
    test:assertEquals(body["safety_mode"], "STRICT");
    test:assertFalse(body.hasKey("tools"));
}

type GenRfProfile record {|
    string name;
    string? nickname;
    int population?;
    GenRfAddress address;
    GenRfAddress[] previous;
|};

type GenRfAddress record {|
    string city;
    string? zip?;
|};

@test:Config
function testGenerateResponseFormatConvertsOptionalAndNilableFields() returns error? {
    string marker = "test-api-key-generate-response-format-optional";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_R_08_2024, serviceUrl = MOCK_SERVICE_URL);
    GenRfProfile profile = check provider->generate(`TEXT:{"name": "Ada", "nickname": null, "population": null, "address": {"city": "London", "zip": null}, "previous": [{"city": "Paris", "zip": "75001"}, {"city": "Rome", "zip": null}]}`);
    test:assertEquals(profile, {
                                   name: "Ada",
                                   nickname: (),
                                   address: {city: "London", zip: ()},
                                   previous: [{city: "Paris", zip: "75001"}, {city: "Rome", zip: ()}]
                               });
    json schema = check (check chatBody(marker)).response_format.json_schema;
    test:assertEquals(check schema.properties.nickname, {'type: ["string", "null"]});
    test:assertEquals(check schema.properties.population, {'type: ["integer", "null"], format: "int64"});
    test:assertEquals(check schema.properties.address.properties.zip, {'type: ["string", "null"]});
    test:assertEquals(check schema.properties.address.required, ["city", "zip"]);
    test:assertEquals(check schema.properties.previous.items.required, ["city", "zip"]);
    test:assertEquals(check schema.required, ["name", "nickname", "population", "address", "previous"]);
    test:assertFalse(schema.toJsonString().includes("nullable"));
}

@test:Config
function testGenerateResponseFormatErrors() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-response-format-errors", COMMAND_R_08_2024,
        serviceUrl = MOCK_SERVICE_URL
    );
    GenPerson|ai:Error notJson = provider->generate(`TEXT:Alice is 30.`);
    assertInvalidGeneration(notJson, "The model's response is not valid JSON.");
    GenPerson|ai:Error wrongType = provider->generate(`TEXT:{"name": "Alice", "age": "thirty"}`);
    assertInvalidGeneration(wrongType, "is not a valid");
    int|ai:Error noResult = provider->generate(`TEXT:{"value": 42}`);
    assertInvalidGeneration(noResult, "The model's JSON response has no 'result' field.");
    GenPerson|ai:Error cutOff = provider->generate(`FINISH:MAX_TOKENS:{"name": "Al`);
    assertInvalidGeneration(cutOff, "increase 'maxTokens'");
}

@test:Config
function testToResponseFormatSchemaKeepsOtherShapes() {
    test:assertEquals(toResponseFormatSchema({'type: "string", nullable: true}), {'type: ["string", "null"]});
    test:assertEquals(toResponseFormatSchema({anyOf: [{'type: "string"}, {'type: "integer"}], nullable: true}),
            {anyOf: [{anyOf: [{'type: "string"}, {'type: "integer"}]}, {'type: "null"}]});
    test:assertEquals(toResponseFormatSchema({'type: ["string", "null"], nullable: true}), {'type: ["string", "null"]});
    test:assertEquals(toResponseFormatSchema({'type: ["string", "integer"], nullable: true}),
            {'type: ["string", "integer", "null"]});
    test:assertEquals(toResponseFormatSchema({'type: "null"}), {'type: "null"});
    test:assertEquals(toResponseFormatSchema({'type: "object", properties: {}}), {'type: "object", properties: {}, required: []});
    test:assertEquals(toResponseFormatSchema({allOf: [{'type: "string", nullable: true}]}),
            {allOf: [{'type: ["string", "null"]}]});
    test:assertEquals(toResponseFormatSchema("not a schema"), "not a schema");
}

@test:Config
function testNormalizeNulls() {
    json schema = {
        'type: "object",
        required: ["kept", "filled", "plain"],
        properties: {
            kept: {'type: "string", nullable: true},
            filled: {'type: "string", nullable: true},
            plain: {'type: "string"},
            listed: {'type: ["integer", "null"]},
            dropped: {'type: "integer"}
        }
    };
    test:assertEquals(normalizeNulls({kept: (), dropped: (), unknown: (), plain: "x"}, schema),
            {kept: (), unknown: (), plain: "x", filled: ()});
    test:assertEquals(normalizeNulls([{dropped: (), plain: "y"}], {'type: "array", items: schema}),
            [{plain: "y", kept: (), filled: ()}]);
    test:assertEquals(normalizeNulls("text", schema), "text");
    test:assertEquals(normalizeNulls({dropped: ()}, true), {dropped: ()});
    test:assertTrue(isNullable({'type: ["integer", "null"]}));
    test:assertTrue(isNullable({'type: "null"}));
    test:assertFalse(isNullable({'type: "integer"}));
    test:assertFalse(isNullable(()));
}

type GenNicknamed record {|
    string name;
    string? nickname;
|};

// Forced-tool replies often leave out an empty nilable field; it is read as `()`.
@test:Config
function testGenerateToolReplyWithoutNilableField() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-missing-nilable", COMMAND_A_03_2025,
        serviceUrl = MOCK_SERVICE_URL
    );
    GenNicknamed value = check provider->generate(`TOOL:getResults:{"name": "Ada"}`);
    test:assertEquals(value, {name: "Ada", nickname: ()});
}

// Property names are data: fields named like schema keywords survive the rewrite.
@test:Config
function testToResponseFormatSchemaKeepsKeywordNamedFields() {
    json original = {
        "required": ["nullable", "properties", "required"],
        "type": "object",
        "properties": {
            "nullable": {"type": "string"},
            "properties": {"type": "string"},
            "required": {"type": "integer", "format": "int64"}
        }
    };
    test:assertEquals(toResponseFormatSchema(original), original);
}

@test:Config
function testToResponseFormatSchemaLetsEnumsBeNull() {
    test:assertEquals(toResponseFormatSchema({
                                                 'type: "object",
                                                 required: ["shade"],
                                                 properties: {
                                                     color: {'type: "string", 'enum: ["GREEN", "RED"]},
                                                     shade: {'type: "string", nullable: true, 'enum: ["GREEN", "RED"]}
                                                 }
                                             }), {
                                                     'type: "object",
                                                     required: ["color", "shade"],
                                                     properties: {
                                                         color: {'type: ["string", "null"], 'enum: ["GREEN", "RED", ()]},
                                                         shade: {'type: ["string", "null"], 'enum: ["GREEN", "RED", ()]}
                                                     }
                                                 });
}

@test:Config
function testToResponseFormatSchemaRewritesUnionMembers() {
    json converted = toResponseFormatSchema({
                                                oneOf: [
                                                    {'type: "object", required: ["city"], properties: {city: {'type: "string"}, zip: {'type: "string"}}},
                                                    {'type: "string"}
                                                ]
                                            });
    test:assertEquals(converted, {
                                     anyOf: [
                                         {'type: "object", required: ["city", "zip"], properties: {city: {'type: "string"}, zip: {'type: ["string", "null"]}}},
                                         {'type: "string"}
                                     ]
                                 });
    test:assertEquals(toResponseFormatSchema({anyOf: [{'type: "integer"}], oneOf: [{'type: "string"}]}),
            {anyOf: [{'type: "integer"}], oneOf: [{'type: "string"}]});
}

// response_format rejects a type list that contains "object", so nilable records use anyOf.
@test:Config
function testToResponseFormatSchemaWrapsNilableObjects() {
    json nilableRecord = {'type: "object", required: ["city"], properties: {city: {'type: "string"}}, nullable: true};
    test:assertEquals(toResponseFormatSchema(nilableRecord), {
                                                                 anyOf: [{'type: "object", required: ["city"], properties: {city: {'type: "string"}}}, {'type: "null"}]
                                                             });
    test:assertEquals(allowNull({'type: ["object", "string"]}),
            {anyOf: [{'type: ["object", "string"]}, {'type: "null"}]});
    test:assertEquals(normalizeNulls({home: {city: "Kandy", zip: ()}}, {
                                                                           'type: "object",
                                                                           required: ["home"],
                                                                           properties: {
                                                                               home: {'type: "object", required: ["city"], properties: {city: {'type: "string"}, zip: {'type: "string"}}, nullable: true}
                                                                           }
                                                                       }), {home: {city: "Kandy"}});
}

@test:Config
function testNormalizeNullsInsideUnionMembers() {
    json schema = {
        oneOf: [
            {'type: "object", required: ["city"], properties: {city: {'type: "string"}, zip: {'type: "string"}}},
            {'type: "string"}
        ]
    };
    test:assertEquals(normalizeNulls({city: "Kandy", zip: ()}, schema), {city: "Kandy"});
    test:assertEquals(normalizeNulls("Kandy", schema), "Kandy");
    test:assertEquals(normalizeNulls({other: ()}, schema), {other: ()});
    test:assertEquals(normalizeNulls([1], {anyOf: [{'type: "array", items: {'type: "integer"}}]}), [1]);
}

@test:Config
function testIsNullableUnionsAndNullType() {
    test:assertTrue(isNullable({anyOf: [{'type: "integer"}, {'type: "null"}]}));
    test:assertTrue(isNullable({oneOf: [{'type: "integer"}, {'type: "string", nullable: true}]}));
    test:assertTrue(isNullable({'type: ()}));
    test:assertFalse(isNullable({anyOf: [{'type: "integer"}, {'type: "string"}]}));
}

@test:Config
function testGenerateModeIgnoresCase() {
    test:assertEquals(generateMode("Command-R-08-2024"), RESPONSE_FORMAT);
    test:assertEquals(generateMode("COMMAND-A-PLUS-05-2026"), AUTO_TOOL);
    test:assertEquals(generateMode("Command-A-03-2025"), FORCED_TOOL);
}

type GenNote record {|
    string? note?;
|};

// An explicit null for an optional nilable field is kept on every path.
@test:Config
function testGenerateKeepsNullForOptionalNilableField() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-optional-nilable", COMMAND_A_03_2025,
        serviceUrl = MOCK_SERVICE_URL
    );
    GenNote value = check provider->generate(`TOOL:getResults:{"note": null}`);
    test:assertEquals(value, {note: ()});
}

// A wrapped nilable target whose schema expresses nil as a union member is filled with () when left out.
@test:Config
function testGenerateMissingWrappedNilableResult() returns error? {
    ModelProvider provider = check new ("test-api-key-generate-missing-nilable-result", COMMAND_A_03_2025,
        serviceUrl = MOCK_SERVICE_URL
    );
    int? value = check provider->generate(`TOOL:getResults:{}`);
    test:assertEquals(value, ());
}

function modelsWithToolChoice() returns map<[string]> => {
    "command-a-03-2025": [COMMAND_A_03_2025],
    "command-a-translate-08-2025": [COMMAND_A_TRANSLATE_08_2025],
    "my-model": ["my-model"]
};

@test:Config {dataProvider: modelsWithToolChoice}
function testGenerateWithToolChoiceRequired(string modelType) returns error? {
    string marker = "test-api-key-generate-tool-choice";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, modelType, serviceUrl = MOCK_SERVICE_URL);
    GenPerson person = check provider->generate(`${GEN_PERSON_ARGUMENTS}`);
    test:assertEquals(person, {name: "Alice", age: 30});
    test:assertEquals(check chatBody(marker), {
                                                  model: modelType,
                                                  messages: [{role: "user", content: GEN_PERSON_ARGUMENTS}],
                                                  'stream: false,
                                                  max_tokens: 4096,
                                                  tools: GEN_PERSON_TOOLS,
                                                  tool_choice: "REQUIRED"
                                              });
}

@test:Config
function testGenerateStringWithoutToolChoiceModelHasNoInstruction() returns error? {
    string marker = "test-api-key-generate-no-tool-choice-text";
    clearCapturedRequests(marker);
    ModelProvider provider = check new (marker, COMMAND_R_08_2024, serviceUrl = MOCK_SERVICE_URL);
    string reply = check provider->generate(`TEXT:plain`);
    test:assertEquals(reply, "plain");
    test:assertEquals(check chatBody(marker), {
                                                  model: "command-r-08-2024",
                                                  messages: [{role: "user", content: "TEXT:plain"}],
                                                  'stream: false,
                                                  max_tokens: 4096
                                              });
}

@test:Config
function testAllModelNamesAreClassified() {
    string[] covered = [
        ...modelsWithAutoTool().keys(),
        ...modelsWithResponseFormat().keys(),
        ...modelsWithToolChoice().keys()
    ];
    foreach string name in [
        COMMAND_A_PLUS_05_2026,
        COMMAND_A_03_2025,
        COMMAND_A_REASONING_08_2025,
        COMMAND_A_VISION_07_2025,
        COMMAND_A_TRANSLATE_08_2025,
        COMMAND_R7B_12_2024,
        COMMAND_R_PLUS_08_2024,
        COMMAND_R_08_2024
    ] {
        test:assertTrue(covered.indexOf(name) is int, name);
    }
}

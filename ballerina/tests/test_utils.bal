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

const MOCK_SERVICE_URL = "http://localhost:9090";
const NO_AUTH_MARKER = "no-auth";
const MOCK_DIMENSION = 4;
const REJECT_EMPTY_SUFFIX = "-reject-empty";
const EMPTY_TEXT_MESSAGE = "invalid request: texts must not contain empty strings";

// A request received by the mock: the raw path, lower-cased header names and the JSON body.
type CapturedRequest record {|
    string path;
    map<string> headers;
    json body;
|};

// Captured requests and FAIL_THEN_OK counters, keyed by marker (the bearer token, or NO_AUTH_MARKER).
isolated map<CapturedRequest[]> capturedRequests = {};
isolated map<int> failThenOkCounters = {};

isolated function captureRequest(string marker, CapturedRequest request) returns int {
    lock {
        CapturedRequest[] requests = capturedRequests[marker] ?: [];
        requests.push(request.clone());
        capturedRequests[marker] = requests;
        return requests.length();
    }
}

// Returns the requests captured for the marker, in arrival order.
isolated function getCapturedRequests(string marker) returns CapturedRequest[] {
    lock {
        return (capturedRequests[marker] ?: []).clone();
    }
}

// Drops the captured requests and FAIL_THEN_OK counters of the marker.
isolated function clearCapturedRequests(string marker) {
    lock {
        _ = capturedRequests.removeIfHasKey(marker);
    }
    lock {
        foreach string key in failThenOkCounters.keys() {
            if key.startsWith(marker + "|") {
                _ = failThenOkCounters.remove(key);
            }
        }
    }
}

// Returns the JSON body of the marker's chat request at the given index.
isolated function chatBody(string marker, int index = 0) returns map<json>|error {
    CapturedRequest[] chatRequests = getCapturedRequests(marker).filter(r => r.path.endsWith("/chat"));
    if chatRequests.length() <= index {
        return error(string `no chat request ${index} captured for '${marker}'`);
    }
    return chatRequests[index].body.ensureType();
}

isolated function nextFailThenOkCount(string marker, string trigger) returns int {
    lock {
        string key = marker + "|" + trigger;
        int count = (failThenOkCounters[key] ?: 0) + 1;
        failThenOkCounters[key] = count;
        return count;
    }
}

// The vector the embed mock returns for a text: [window, position, tail...]. The tail is 0.5 for float,
// alternating -128/127 for int8 and 0/255 for uint8, so the integer range limits are exercised.
isolated function mockVector(int window, int position, int dimension = MOCK_DIMENSION,
        string embeddingType = "float") returns float[] {
    float[] vector = [];
    foreach int i in 0 ..< dimension {
        if i == 0 {
            vector.push(<float>window);
        } else if i == 1 {
            vector.push(<float>position);
        } else if embeddingType == "int8" {
            vector.push(i % 2 == 0 ? -128.0 : 127.0);
        } else if embeddingType == "uint8" {
            vector.push(i % 2 == 0 ? 0.0 : 255.0);
        } else {
            vector.push(0.5);
        }
    }
    return vector;
}

isolated function repeatText(string text, int times) returns string {
    string[] parts = [];
    foreach int i in 0 ..< times {
        parts.push(text);
    }
    return string:'join("", ...parts);
}

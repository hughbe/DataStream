import XCTest

#if !canImport(ObjectiveC)
public func allTests() -> [XCTestCaseEntry] {
    return [
        testCase(DataStreamTests.allTests),
        testCase(RobustnessTests.allTests),
        testCase(StringTests.allTests),
        testCase(NewAPITests.allTests),
    ]
}
#endif

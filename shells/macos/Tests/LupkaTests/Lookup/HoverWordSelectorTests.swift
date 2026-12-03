import CoreGraphics
import Testing

@testable import Lupka

@Test
func selectorReturnsDirectHitAsStructuredData() throws {
    let target = RecognizedWord(
        text: "target",
        boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
        displayID: 1
    )
    let capture = try makeHoverCapture(pointer: CGPoint(x: 35, y: 25))

    let selection = HoverWordSelector().select(
        words: [
            RecognizedWord(
                text: "another line",
                boundingBox: CGRect(x: 20, y: 60, width: 50, height: 10),
                displayID: 1
            ),
            target,
        ],
        in: capture
    )

    #expect(selection == WordSelection(target: target, sourceLine: "target"))
}

@Test
func selectorIncludesThreePixelToleranceOnEveryEdgeAndCorner() throws {
    let target = RecognizedWord(
        text: "target",
        boundingBox: CGRect(x: 20, y: 20, width: 20, height: 10),
        displayID: 1
    )

    for pointer in [CGPoint(x: 17, y: 17), CGPoint(x: 43, y: 33)] {
        let selection = HoverWordSelector().select(
            words: [target],
            in: try makeHoverCapture(pointer: pointer)
        )
        #expect(selection?.target == target)
    }
}

@Test
func selectorUsesNearestBoxWithinFourteenPixels() throws {
    let nearest = RecognizedWord(
        text: "nearest",
        boundingBox: CGRect(x: 20, y: 20, width: 20, height: 10),
        displayID: 1
    )
    let farther = RecognizedWord(
        text: "farther",
        boundingBox: CGRect(x: 60, y: 20, width: 20, height: 10),
        displayID: 1
    )
    let capture = try makeHoverCapture(pointer: CGPoint(x: 6, y: 25))

    let selection = HoverWordSelector().select(words: [farther, nearest], in: capture)

    #expect(selection?.target == nearest)
}

@Test
func selectorReturnsNoWordBeyondFourteenPixels() throws {
    let word = RecognizedWord(
        text: "word",
        boundingBox: CGRect(x: 20, y: 20, width: 20, height: 10),
        displayID: 1
    )
    let capture = try makeHoverCapture(pointer: CGPoint(x: 5.9, y: 25))

    #expect(HoverWordSelector().select(words: [word], in: capture) == nil)
}

@Test
func selectorBreaksDirectHitTiesFromLeftToRight() throws {
    let first = RecognizedWord(
        text: "first",
        boundingBox: CGRect(x: 20, y: 20, width: 10, height: 10),
        displayID: 1
    )
    let second = RecognizedWord(
        text: "second",
        boundingBox: CGRect(x: 26, y: 20, width: 10, height: 10),
        displayID: 1
    )
    let capture = try makeHoverCapture(pointer: CGPoint(x: 23, y: 25))

    let selection = HoverWordSelector().select(words: [second, first], in: capture)

    #expect(selection?.target == first)
}

@Test
func selectorBreaksNearestDistanceTiesFromTopToBottom() throws {
    let first = RecognizedWord(
        text: "first",
        boundingBox: CGRect(x: 20, y: 20, width: 10, height: 10),
        displayID: 1
    )
    let second = RecognizedWord(
        text: "second",
        boundingBox: CGRect(x: 20, y: 40, width: 10, height: 10),
        displayID: 1
    )
    let capture = try makeHoverCapture(pointer: CGPoint(x: 25, y: 35))

    let selection = HoverWordSelector().select(words: [second, first], in: capture)

    #expect(selection?.target == first)
}

@Test
func selectorOnlyHitTestsWordsOnPointerDisplay() throws {
    let word = RecognizedWord(
        text: "other display",
        boundingBox: CGRect(x: 20, y: 20, width: 40, height: 10),
        displayID: 2
    )
    let capture = try makeHoverCapture(pointer: CGPoint(x: 35, y: 25))

    #expect(HoverWordSelector().select(words: [word], in: capture) == nil)
}

@Test
func selectorBuildsLeftToRightContextOnTheSameVisualLine() throws {
    let target = RecognizedWord(
        text: "target",
        boundingBox: CGRect(x: 40, y: 40, width: 20, height: 10),
        displayID: 1
    )
    let words = [
        RecognizedWord(
            text: "after",
            boundingBox: CGRect(x: 70, y: 40, width: 20, height: 20),
            displayID: 1
        ),
        RecognizedWord(
            text: "below",
            boundingBox: CGRect(x: 5, y: 56.1, width: 20, height: 10),
            displayID: 1
        ),
        target,
        RecognizedWord(
            text: "above",
            boundingBox: CGRect(x: 5, y: 27.9, width: 20, height: 6),
            displayID: 1
        ),
        RecognizedWord(
            text: "before",
            boundingBox: CGRect(x: 5, y: 42, width: 20, height: 10),
            displayID: 1
        ),
    ]

    let selection = HoverWordSelector().select(
        words: words,
        in: try makeHoverCapture(pointer: CGPoint(x: 45, y: 45))
    )

    #expect(selection?.target == target)
    #expect(selection?.sourceLine == "before target after")
}

@Test
func selectorExcludesAdjacentLinesAndTextAcrossALargeGap() throws {
    let target = RecognizedWord(
        text: "target",
        boundingBox: CGRect(x: 40, y: 40, width: 20, height: 12),
        displayID: 1
    )
    let words = [
        RecognizedWord(
            text: "unrelated",
            boundingBox: CGRect(x: 120, y: 40, width: 50, height: 12),
            displayID: 1
        ),
        RecognizedWord(
            text: "below",
            boundingBox: CGRect(x: 40, y: 54, width: 20, height: 12),
            displayID: 1
        ),
        RecognizedWord(
            text: "after",
            boundingBox: CGRect(x: 65, y: 40, width: 20, height: 12),
            displayID: 1
        ),
        target,
        RecognizedWord(
            text: "above",
            boundingBox: CGRect(x: 40, y: 26, width: 20, height: 12),
            displayID: 1
        ),
        RecognizedWord(
            text: "before",
            boundingBox: CGRect(x: 5, y: 40, width: 20, height: 12),
            displayID: 1
        ),
    ]

    let selection = HoverWordSelector().select(
        words: words,
        in: try makeHoverCapture(pointer: CGPoint(x: 50, y: 45))
    )

    #expect(selection?.sourceLine == "before target after")
}

@Test
func selectorJoinsCrossDisplayContextUsingGlobalCoordinatesAndPixelScales() throws {
    let capture = LookupCapture(
        displays: [
            CapturedDisplayFrame(
                image: try makeImage(width: 200, height: 200),
                displayID: 1,
                displayFrame: CGRect(x: 0, y: 0, width: 100, height: 100)
            ),
            CapturedDisplayFrame(
                image: try makeImage(width: 100, height: 200),
                displayID: 2,
                displayFrame: CGRect(x: -100, y: -20, width: 100, height: 100)
            ),
            CapturedDisplayFrame(
                image: try makeImage(width: 100, height: 100),
                displayID: 3,
                displayFrame: CGRect(x: 100, y: 20, width: 200, height: 100)
            ),
        ],
        pointer: CGPoint(x: 60, y: 55),
        pointerDisplayID: 1
    )
    let target = RecognizedWord(
        text: "target",
        boundingBox: CGRect(x: 100, y: 100, width: 40, height: 20),
        displayID: 1
    )
    let words = [
        RecognizedWord(
            text: "right",
            boundingBox: CGRect(x: 0, y: 30, width: 40, height: 10),
            displayID: 3
        ),
        target,
        RecognizedWord(
            text: "unrelated",
            boundingBox: CGRect(x: 0, y: 50, width: 40, height: 10),
            displayID: 3
        ),
        RecognizedWord(
            text: "left",
            boundingBox: CGRect(x: 70, y: 140, width: 20, height: 20),
            displayID: 2
        ),
    ]

    let selection = HoverWordSelector().select(words: words, in: capture)

    #expect(selection?.target == target)
    #expect(selection?.sourceLine == "left target right")
}

private func makeHoverCapture(pointer: CGPoint) throws -> LookupCapture {
    LookupCapture(
        displays: [
            CapturedDisplayFrame(
                image: try makeImage(width: 100, height: 100),
                displayID: 1,
                displayFrame: CGRect(x: 0, y: 0, width: 100, height: 100)
            )
        ],
        pointer: pointer,
        pointerDisplayID: 1
    )
}

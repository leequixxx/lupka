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

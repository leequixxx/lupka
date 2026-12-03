import CoreGraphics

struct WordSelection: Equatable {
    let target: RecognizedWord
    let sourceLine: String
}

struct HoverWordSelector {
    private let hitTolerance: CGFloat = 3
    private let nearestWordTolerance: CGFloat = 14

    func select(words: [RecognizedWord], in capture: LookupCapture) -> WordSelection? {
        guard let pointer = capture.pointerInImage else {
            return nil
        }

        let candidates = words.indices
            .map { Candidate(word: words[$0], index: $0) }
            .filter { $0.word.displayID == capture.pointerDisplayID }
        let directHit = candidates
            .filter { containsWithTolerance(pointer, $0.word.boundingBox) }
            .min(by: isInReadingOrder)
        let target: Candidate?
        if let directHit {
            target = directHit
        } else {
            target = candidates
                .map { ($0, squaredDistance(from: pointer, to: $0.word.boundingBox)) }
                .filter { $0.1 <= nearestWordTolerance * nearestWordTolerance }
                .min { lhs, rhs in
                    if lhs.1 != rhs.1 {
                        return lhs.1 < rhs.1
                    }
                    return isInReadingOrder(lhs.0, rhs.0)
                }?.0
        }

        guard let target,
              let sourceLine = sourceLine(for: target, words: words, capture: capture) else {
            return nil
        }
        return WordSelection(target: target.word, sourceLine: sourceLine)
    }

    private func sourceLine(
        for target: Candidate,
        words: [RecognizedWord],
        capture: LookupCapture
    ) -> String? {
        guard let targetRect = capture.desktopRect(
            forImageRect: target.word.boundingBox,
            displayID: target.word.displayID
        )?.standardized else {
            return nil
        }

        let lineWords = words.indices
            .compactMap { index -> GlobalWord? in
                let word = words[index]
                guard let rect = capture.desktopRect(
                    forImageRect: word.boundingBox,
                    displayID: word.displayID
                )?.standardized else {
                    return nil
                }
                return GlobalWord(
                    candidate: Candidate(word: word, index: index),
                    rect: rect
                )
            }
            .filter { isOnTargetLine($0.rect, targetRect: targetRect) }
            .sorted(by: isInGlobalReadingOrder)
        guard let targetIndex = lineWords.firstIndex(where: {
            $0.candidate.index == target.index
        }) else {
            return nil
        }

        var startIndex = targetIndex
        while startIndex > 0,
              !hasLargeHorizontalGap(
                between: lineWords[startIndex - 1],
                and: lineWords[startIndex],
                targetHeight: targetRect.height
              ) {
            startIndex -= 1
        }
        var endIndex = targetIndex
        while endIndex + 1 < lineWords.count,
              !hasLargeHorizontalGap(
                between: lineWords[endIndex],
                and: lineWords[endIndex + 1],
                targetHeight: targetRect.height
              ) {
            endIndex += 1
        }
        return lineWords[startIndex...endIndex]
            .map(\.candidate.word.text)
            .joined(separator: " ")
    }

    private func isOnTargetLine(_ rect: CGRect, targetRect: CGRect) -> Bool {
        let overlap = max(0, min(rect.maxY, targetRect.maxY) - max(rect.minY, targetRect.minY))
        let minimumHeight = min(rect.height, targetRect.height)
        return minimumHeight > 0 && overlap >= minimumHeight * 0.5
    }

    private func hasLargeHorizontalGap(
        between lhs: GlobalWord,
        and rhs: GlobalWord,
        targetHeight: CGFloat
    ) -> Bool {
        guard lhs.candidate.word.displayID == rhs.candidate.word.displayID else {
            return false
        }
        let gap = max(0, rhs.rect.minX - lhs.rect.maxX)
        return gap > max(24, targetHeight * 2)
    }

    private func isInGlobalReadingOrder(_ lhs: GlobalWord, _ rhs: GlobalWord) -> Bool {
        if lhs.rect.minX != rhs.rect.minX {
            return lhs.rect.minX < rhs.rect.minX
        }
        if lhs.rect.minY != rhs.rect.minY {
            return lhs.rect.minY < rhs.rect.minY
        }
        if lhs.rect.maxX != rhs.rect.maxX {
            return lhs.rect.maxX < rhs.rect.maxX
        }
        if lhs.rect.maxY != rhs.rect.maxY {
            return lhs.rect.maxY < rhs.rect.maxY
        }
        return isInReadingOrder(lhs.candidate, rhs.candidate)
    }

    private func containsWithTolerance(_ point: CGPoint, _ rect: CGRect) -> Bool {
        let expandedRect = rect.standardized.insetBy(dx: -hitTolerance, dy: -hitTolerance)
        return point.x >= expandedRect.minX && point.x <= expandedRect.maxX
            && point.y >= expandedRect.minY && point.y <= expandedRect.maxY
    }

    private func squaredDistance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let rect = rect.standardized
        let dx = max(0, rect.minX - point.x, point.x - rect.maxX)
        let dy = max(0, rect.minY - point.y, point.y - rect.maxY)
        return dx * dx + dy * dy
    }

    private func isInReadingOrder(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        let lhsRect = lhs.word.boundingBox.standardized
        let rhsRect = rhs.word.boundingBox.standardized
        if lhsRect.minY != rhsRect.minY {
            return lhsRect.minY < rhsRect.minY
        }
        if lhsRect.minX != rhsRect.minX {
            return lhsRect.minX < rhsRect.minX
        }
        if lhsRect.maxY != rhsRect.maxY {
            return lhsRect.maxY < rhsRect.maxY
        }
        if lhsRect.maxX != rhsRect.maxX {
            return lhsRect.maxX < rhsRect.maxX
        }
        if lhs.word.text != rhs.word.text {
            return lhs.word.text < rhs.word.text
        }
        return lhs.index < rhs.index
    }
}

private struct Candidate {
    let word: RecognizedWord
    let index: Int
}

private struct GlobalWord {
    let candidate: Candidate
    let rect: CGRect
}

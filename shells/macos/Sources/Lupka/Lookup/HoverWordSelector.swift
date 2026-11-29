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

        guard let target else {
            return nil
        }
        return WordSelection(target: target.word, sourceLine: target.word.text)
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

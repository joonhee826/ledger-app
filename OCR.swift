import Vision
import UIKit

/// Vision이 준 텍스트 조각을 y좌표가 비슷한 것끼리 한 줄로 묶음 (왼쪽 → 오른쪽)
func rows(from observations: [VNRecognizedTextObservation]) -> [String] {
    struct Piece { let text: String; let midY: CGFloat; let minX: CGFloat }

    let pieces = observations.compactMap { o -> Piece? in
        guard let t = o.topCandidates(1).first?.string else { return nil }
        return Piece(text: t, midY: o.boundingBox.midY, minX: o.boundingBox.minX)
    }
    .sorted { $0.midY > $1.midY }          // Vision은 y=0이 아래 → 내림차순이 위→아래

    var grouped: [[Piece]] = []
    for p in pieces {
        // 같은 줄(0.012 이내)이면 합침. 이 값은 실기기 결과를 보고 조정할 수 있음
        if let first = grouped.last?.first, abs(first.midY - p.midY) < 0.012 {
            grouped[grouped.count - 1].append(p)
        } else {
            grouped.append([p])
        }
    }
    return grouped.map { $0.sorted { $0.minX < $1.minX }.map(\.text).joined(separator: " ") }
}

enum OCR {
    static func recognizeRows(from image: UIImage) async throws -> [String] {
        guard let cg = image.cgImage else { return [] }
        return try await Task.detached(priority: .userInitiated) {
            try recognizeSync(cg)
        }.value
    }

    private static func recognizeSync(_ cg: CGImage) throws -> [String] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = ["ko-KR", "en-US"]
        req.usesLanguageCorrection = false       // 숫자/계좌번호를 "교정"해버리는 걸 방지
        try VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
        return rows(from: req.results ?? [])
    }
}

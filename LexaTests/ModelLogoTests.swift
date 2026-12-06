import SwiftUI
import Testing
@testable import Lexa

struct ModelLogoTests {
    @Test func everyVectorMarkDrawsInsideItsRect() {
        let rect = CGRect(x: 3, y: 5, width: 17, height: 11.5)
        for brand in ModelBrand.allCases {
            switch brand.glyph {
            case .fill(let draw), .stroke(let draw, _, _):
                let path = draw(rect)
                #expect(!path.isEmpty, "\(brand)")
                #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect), "\(brand)")
            case .symbol(let name):
                #expect(!name.isEmpty, "\(brand)")
            }
        }
    }
}

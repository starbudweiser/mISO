import Foundation
import mISOCore
import XCTest

final class L10nTests: XCTestCase {
    func testAllLanguagesHaveIdenticalKeys() {
        let frKeys = Set(L10n.tables["fr"]!.keys)
        XCTAssertFalse(frKeys.isEmpty)

        for lang in L10n.supported {
            guard let table = L10n.tables[lang] else {
                XCTFail("Table manquante pour \(lang)")
                continue
            }
            let keys = Set(table.keys)
            XCTAssertEqual(keys, frKeys, "Clés différentes entre fr et \(lang) : manquantes=\(frKeys.subtracting(keys)), en trop=\(keys.subtracting(frKeys))")
            for (k, v) in table {
                XCTAssertFalse(v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Texte vide pour \(lang).\(k)")
            }
        }
    }

    func testRequiredAboutAndUpdateKeysPresent() {
        let required = [
            "about.menu", "about.version", "about.tagline", "about.authors",
            "about.license", "about.disclaimer", "about.credit", "about.support",
            "upd.section", "upd.autoInstall", "upd.autoInstallDesc", "upd.installedVersion", "upd.checkNow"
        ]
        for lang in L10n.supported {
            let table = L10n.tables[lang]!
            for key in required {
                XCTAssertNotNil(table[key], "Clé obligatoire absente : \(lang).\(key)")
            }
        }
    }
}

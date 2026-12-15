import XCTest
@testable import DeskWebCore

final class PlaceNameTests: XCTestCase {
    func testCidadeSemBairro() {
        let place = PlaceName.make(city: "Curitiba", state: "PR", country: "Brasil")
        XCTAssertEqual(place, PlaceName(label: "Curitiba, PR, Brasil", name: "Curitiba"))
    }

    func testBairroEntraNoRotuloENoNomeComACidade() {
        let place = PlaceName.make(neighborhood: "Vila Mariana", city: "São Paulo", state: "SP", country: "Brasil")
        XCTAssertEqual(place?.label, "Vila Mariana, São Paulo, SP, Brasil")
        XCTAssertEqual(place?.name, "Vila Mariana, São Paulo")
    }

    func testBairrosDaMesmaCidadeTemRotulosDiferentes() {
        let a = PlaceName.make(neighborhood: "Moema", city: "São Paulo", state: "SP")
        let b = PlaceName.make(neighborhood: "Santana", city: "São Paulo", state: "SP")
        XCTAssertNotEqual(a?.label, b?.label)
    }

    func testEnderecoGuardaBairroECidadeComoNome() {
        let place = PlaceName.make(street: "Rua Domingos de Morais, 100", neighborhood: "Vila Mariana",
                                   city: "São Paulo", state: "SP", country: "Brasil")
        XCTAssertEqual(place?.label, "Rua Domingos de Morais, 100, Vila Mariana, São Paulo, SP, Brasil")
        XCTAssertEqual(place?.name, "Vila Mariana, São Paulo")
    }

    func testRepetidosEVaziosSaemDoRotulo() {
        let place = PlaceName.make(street: "", neighborhood: "  ", city: "Brasília", state: "Brasília", country: "Brasil")
        XCTAssertEqual(place, PlaceName(label: "Brasília, Brasil", name: "Brasília"))
    }

    func testBairroSemCidadeViraONomeSozinho() {
        XCTAssertEqual(PlaceName.make(neighborhood: "Centro", city: nil)?.name, "Centro")
    }

    func testBairroIgualACidadeNaoRepete() {
        XCTAssertEqual(PlaceName.make(neighborhood: "Brasília", city: "Brasília")?.name, "Brasília")
    }

    func testSemCidadeNemBairroNaoTemNome() {
        XCTAssertNil(PlaceName.make(street: "Rua A", city: nil, state: "SP"))
    }
}

import XCTest
@testable import DeskWebCore

final class WeatherTests: XCTestCase {
    private func response(code: Int, precipitation: Double = 0, hourly: [Double] = [0, 0, 0, 0]) -> Data {
        let hours = ["2026-12-11T11:00", "2026-12-11T12:00", "2026-12-11T13:00", "2026-12-11T14:00"]
        let json = """
        {"latitude":-23.5,"longitude":-46.625,
         "current":{"time":"2026-12-11T14:15","interval":900,"temperature_2m":23.4,"apparent_temperature":24.1,
                    "weather_code":\(code),"wind_speed_10m":12.0,"wind_gusts_10m":31.5,"is_day":1,"precipitation":\(precipitation)},
         "hourly":{"time":\(hours),"precipitation":\(hourly)}}
        """
        return Data(json.utf8)
    }

    func testParsesCurrentWeather() throws {
        let w = try OpenMeteo.parse(response(code: 3))
        XCTAssertEqual(w.temperature, 23.4)
        XCTAssertEqual(w.apparent, 24.1)
        XCTAssertEqual(w.code, 3)
        XCTAssertEqual(w.windGusts, 31.5)
        XCTAssertTrue(w.isDay)
        XCTAssertFalse(w.rainRecently)
        XCTAssertEqual(w.updatedAt, "2026-12-11T14:15")
        XCTAssertEqual(w.summary, "23° · Nublado")
    }

    func testRainInThePreviousTwoHoursCountsAsRecentRain() throws {
        XCTAssertTrue(try OpenMeteo.parse(response(code: 1, hourly: [0, 0, 1.2, 0])).rainRecently)
        // Três horas atrás já não conta.
        XCTAssertFalse(try OpenMeteo.parse(response(code: 1, hourly: [2, 0, 0, 0])).rainRecently)
        // A hora em curso (14h) não é "antes".
        XCTAssertFalse(try OpenMeteo.parse(response(code: 1, hourly: [0, 0, 0, 3])).rainRecently)
    }

    func testStillRainingIsNotRecentRain() throws {
        XCTAssertFalse(try OpenMeteo.parse(response(code: 61, precipitation: 0.4, hourly: [0, 1, 1, 1])).rainRecently)
    }

    func testInvalidResponseThrows() {
        XCTAssertThrowsError(try OpenMeteo.parse(Data("{\"error\":true}".utf8))) {
            XCTAssertEqual($0 as? WeatherError, .invalidResponse)
        }
    }

    func testURLAsksForCurrentAndPastHours() throws {
        let url = OpenMeteo.url(latitude: -23.55051, longitude: -46.63331)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        XCTAssertEqual(url.host, "api.open-meteo.com")
        XCTAssertEqual(value("latitude"), "-23.5505")
        XCTAssertEqual(value("longitude"), "-46.6333")
        XCTAssertEqual(value("past_hours"), "3")
        XCTAssertEqual(value("forecast_hours"), "168")
        XCTAssertEqual(value("forecast_days"), "7")
        XCTAssertTrue(value("current")?.contains("weather_code") == true)
        XCTAssertTrue(value("hourly")?.contains("precipitation_probability") == true)
        XCTAssertTrue(value("daily")?.contains("temperature_2m_max") == true)
    }

    func testParsesHourlyAndDailyForecast() throws {
        let json = """
        {"current":{"time":"2026-12-11T14:15","temperature_2m":23.4,"weather_code":3,"is_day":1,"precipitation":0},
         "hourly":{"time":["2026-12-11T12:00","2026-12-11T13:00","2026-12-11T14:00","2026-12-11T15:00"],
                   "temperature_2m":[22,23,23.4,24.5],"apparent_temperature":[22,23,24,25],
                   "weather_code":[3,3,3,61],"precipitation_probability":[0,0,10,70],
                   "precipitation":[0,0,0,1.2],"wind_speed_10m":[10,11,12,null],"is_day":[1,1,1,1]},
         "daily":{"time":["2026-12-11","2026-12-12"],"weather_code":[61,0],
                  "temperature_2m_max":[26,29],"temperature_2m_min":[18,19],
                  "precipitation_probability_max":[70,5],"precipitation_sum":[4.1,0],
                  "sunrise":["2026-12-11T05:12","2026-12-12T05:12"],"sunset":["2026-12-11T18:40","2026-12-12T18:41"]}}
        """
        let w = try OpenMeteo.parse(Data(json.utf8))
        // Começa na hora em curso: as passadas ficam de fora.
        XCTAssertEqual(w.hourly?.map(\.time), ["2026-12-11T14:00", "2026-12-11T15:00"])
        XCTAssertEqual(w.hourly?.last, WeatherHour(time: "2026-12-11T15:00", temperature: 24.5, apparent: 25, code: 61,
                                                   precipitationProbability: 70, precipitation: 1.2, windSpeed: nil, isDay: true))
        XCTAssertEqual(w.daily?.count, 2)
        XCTAssertEqual(w.daily?.first, WeatherDay(date: "2026-12-11", code: 61, max: 26, min: 18, precipitationProbability: 70,
                                                  precipitation: 4.1, sunrise: "2026-12-11T05:12", sunset: "2026-12-11T18:40"))
    }

    func testMissingForecastFieldsBecomeNull() throws {
        // Resposta antiga, só com a chuva por hora: a previsão vem sem os campos que faltam.
        let w = try OpenMeteo.parse(response(code: 3))
        XCTAssertEqual(w.hourly, [WeatherHour(time: "2026-12-11T14:00", precipitation: 0)])
        XCTAssertNil(w.daily)
    }

    func testConditionNames() {
        XCTAssertEqual(WeatherSnapshot.condition(code: 0), "Céu limpo")
        XCTAssertEqual(WeatherSnapshot.condition(code: 45), "Neblina")
        XCTAssertEqual(WeatherSnapshot.condition(code: 99), "Tempestade com granizo")
        XCTAssertEqual(WeatherSnapshot.condition(code: 42), "Tempo indefinido")
    }

    func testContextSendsWeatherOrNull() throws {
        var context = DeskContext(screen: .init(id: "A", name: "Tela", index: 1), space: nil, interactive: false)
        XCTAssertTrue(context.json().contains(",\"weather\":null"))
        context.weather = WeatherSnapshot(temperature: 20, code: 0, windSpeed: 5, windGusts: 9, isDay: true, updatedAt: "x")
        let decoded = try JSONDecoder().decode(DeskContext.self, from: Data(context.json().utf8))
        XCTAssertEqual(decoded.weather?.temperature, 20)
    }

    func testNewSettingsDefaultsAndQuery() throws {
        let old = try JSONDecoder().decode(PageSettings.self, from: Data("{\"city\":\"Recife\"}".utf8))
        XCTAssertTrue(old.sunPath)
        XCTAssertFalse(old.weather)
        XCTAssertTrue(old.weatherEffects)
        XCTAssertTrue(old.weatherInfo)
        var s = PageSettings()
        s.sunPath = false
        s.weather = true
        let query = Dictionary(uniqueKeysWithValues: s.queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["deskweb_sun_path"], "0")
        XCTAssertEqual(query["deskweb_weather"], "1")
        XCTAssertEqual(query["deskweb_weather_effects"], "1")
    }
}

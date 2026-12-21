/// Studio'da kaydedilmiş kullanıcı profili; `profile` miras aldığı sistem profilinin `filament_id`'si.
struct FilamentPreset: Equatable, Sendable {
    let brand, material, profile: String
}

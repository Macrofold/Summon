import SwiftUI

// MARK: - Desktop Theme Study Catalog (16 Dual-Mode Studio Craft Themes)

extension ThemeCatalog {

    // MARK: S1. Prism (Pearl ↔ Smoked Violet)
    public static let prism = AppTheme(
        id: "prism",
        name: "Prism",
        tagline: "A pearl edge that catches the light",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            customTitleFontName: "SpaceGroteskLight-SemiBold", customBodyFontName: "Geist",
            titleWeightValue: 600, titleTracking: -0.02,
            materialStyle: .prismGlass,
            panelCornerRadius: 15, cardCornerRadius: 15, controlCornerRadius: 9,
            borderWidth: 1.5, prefersGlassChrome: true,
            cardFrameStyle: .spectralRim, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#211C31", backdropOpacity: 0.24, backdropOpaqueHex: "#EEEAF6",
            panelSurfaceHex: "#FFFCFF", panelHeaderHex: "#F3F0FA", inputBackgroundHex: "#F3F0FA",
            subtleFillHex: "#EEEAF6", borderHex: "#A19AAC", strongBorderHex: "#514B64",
            textPrimaryHex: "#211C31", textSecondaryHex: "#514B64", textTertiaryHex: "#766F8A",
            accentHex: "#59419B", accentTextHex: "#FFFFFF", iconAccentHex: "#59419B",
            glassTintHex: "#FFFCFF", gridDotHex: "#6847B5", glowHex: "#A5AEDC", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0D0B14", backdropOpacity: 0.50, backdropOpaqueHex: "#171521",
            panelSurfaceHex: "#2E293B", panelHeaderHex: "#252131", inputBackgroundHex: "#211D2C",
            subtleFillHex: "#252131", borderHex: "#746983", strongBorderHex: "#C8BFD9",
            textPrimaryHex: "#F6F2FF", textSecondaryHex: "#C8BFD9", textTertiaryHex: "#9A8FB3",
            accentHex: "#C8A9FF", accentTextHex: "#271933", iconAccentHex: "#C8A9FF",
            glassTintHex: "#2E293B", gridDotHex: "#D4C2FF", glowHex: "#C8A9FF", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "prism-pearl", name: "Pearl", backgroundHex: "#FFFCFF", foregroundHex: "#211C31", darkBackgroundHex: "#2E293B", darkForegroundHex: "#F6F2FF"),
            CardColorPreset(id: "prism-lavender", name: "Lavender", backgroundHex: "#F3ECFC", foregroundHex: "#271B45", darkBackgroundHex: "#362B4A", darkForegroundHex: "#F5EEFF"),
            CardColorPreset(id: "prism-mint", name: "Refract", backgroundHex: "#EAF7F2", foregroundHex: "#19382E", darkBackgroundHex: "#213834", darkForegroundHex: "#EAFBF5"),
            CardColorPreset(id: "prism-smoked", name: "Smoked", backgroundHex: "#2E293B", foregroundHex: "#F6F2FF", darkBackgroundHex: "#201B2B", darkForegroundHex: "#F6F2FF")
        ]
    )

    // MARK: S2. Silverline (Bead-Blasted Silver ↔ Anodized Graphite)
    public static let silverline = AppTheme(
        id: "silverline",
        name: "Silverline",
        tagline: "Brushed alloy and a cut metal edge",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            customTitleFontName: "Geist", customBodyFontName: "Geist",
            titleWeightValue: 600, titleTracking: -0.025,
            materialStyle: .industrialMatte,
            panelCornerRadius: 6, cardCornerRadius: 6, controlCornerRadius: 5,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .cutMetal, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1C2122", backdropOpacity: 0.24, backdropOpaqueHex: "#DBDEDA",
            panelSurfaceHex: "#F4F5F3", panelHeaderHex: "#E6E8E5", inputBackgroundHex: "#EAECE9",
            subtleFillHex: "#E6E8E5", borderHex: "#919B9A", strongBorderHex: "#465051",
            textPrimaryHex: "#222626", textSecondaryHex: "#465051", textTertiaryHex: "#6B7475",
            accentHex: "#285C62", accentTextHex: "#FFFFFF", iconAccentHex: "#285C62",
            glassTintHex: "#F4F5F3", gridDotHex: "#245D64", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0B0E0F", backdropOpacity: 0.52, backdropOpaqueHex: "#171B1C",
            panelSurfaceHex: "#303738", panelHeaderHex: "#242A2B", inputBackgroundHex: "#1F2526",
            subtleFillHex: "#242A2B", borderHex: "#707A79", strongBorderHex: "#BEC8C5",
            textPrimaryHex: "#F2F5F3", textSecondaryHex: "#BEC8C5", textTertiaryHex: "#8F9A98",
            accentHex: "#A2D4CA", accentTextHex: "#102E2A", iconAccentHex: "#A2D4CA",
            glassTintHex: "#303738", gridDotHex: "#B8E2DA", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "sl-alloy", name: "Alloy", backgroundHex: "#F4F5F3", foregroundHex: "#222626", darkBackgroundHex: "#303738", darkForegroundHex: "#F2F5F3"),
            CardColorPreset(id: "sl-silver", name: "Brushed", backgroundHex: "#E6E8E5", foregroundHex: "#222626", darkBackgroundHex: "#242A2B", darkForegroundHex: "#F2F5F3"),
            CardColorPreset(id: "sl-mineral", name: "Mineral", backgroundHex: "#E4F0EE", foregroundHex: "#16363A", darkBackgroundHex: "#1F3536", darkForegroundHex: "#EBF7F5"),
            CardColorPreset(id: "sl-graphite", name: "Anodized", backgroundHex: "#303738", foregroundHex: "#F2F5F3", darkBackgroundHex: "#1B2021", darkForegroundHex: "#F2F5F3")
        ]
    )

    // MARK: S3. Fieldnotes (Ivory Leaf ↔ Tobacco Cover)
    public static let fieldnotes = AppTheme(
        id: "fieldnotes",
        name: "Fieldnotes",
        tagline: "A notebook for working words",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system,
            customTitleFontName: "Newsreader 16pt 18pt", customBodyFontName: "Geist",
            titleWeightValue: 500, titleTracking: -0.02,
            materialStyle: .cleanFlat,
            panelCornerRadius: 4, cardCornerRadius: 4, controlCornerRadius: 4,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .boundLeaf, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#261E16", backdropOpacity: 0.25, backdropOpaqueHex: "#F0E5D0",
            panelSurfaceHex: "#FFF9ED", panelHeaderHex: "#E8D8BD", inputBackgroundHex: "#F6ECD9",
            subtleFillHex: "#EFE2CB", borderHex: "#AB9780", strongBorderHex: "#585447",
            textPrimaryHex: "#282822", textSecondaryHex: "#585447", textTertiaryHex: "#7A7362",
            accentHex: "#8B341F", accentTextHex: "#FFFFFF", iconAccentHex: "#8B341F",
            glassTintHex: "#FFF9ED", gridDotHex: "#813C21", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#17120E", backdropOpacity: 0.52, backdropOpaqueHex: "#312B25",
            panelSurfaceHex: "#3A3028", panelHeaderHex: "#413428", inputBackgroundHex: "#2D251F",
            subtleFillHex: "#332922", borderHex: "#8C7662", strongBorderHex: "#D5C4AA",
            textPrimaryHex: "#F8EAD4", textSecondaryHex: "#D5C4AA", textTertiaryHex: "#A8957C",
            accentHex: "#FFAE88", accentTextHex: "#362019", iconAccentHex: "#FFAE88",
            glassTintHex: "#3A3028", gridDotHex: "#FFD99E", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "fn-ivory", name: "Ivory", backgroundHex: "#FFF9ED", foregroundHex: "#282822", darkBackgroundHex: "#3A3028", darkForegroundHex: "#F8EAD4"),
            CardColorPreset(id: "fn-kraft", name: "Kraft", backgroundHex: "#F0E5D0", foregroundHex: "#282822", darkBackgroundHex: "#45382E", darkForegroundHex: "#F8EAD4"),
            CardColorPreset(id: "fn-oxide", name: "Oxide", backgroundHex: "#F7E5DC", foregroundHex: "#4E1D12", darkBackgroundHex: "#4A2A20", darkForegroundHex: "#FCEAE0"),
            CardColorPreset(id: "fn-tobacco", name: "Tobacco", backgroundHex: "#3A3028", foregroundHex: "#F8EAD4", darkBackgroundHex: "#29211B", darkForegroundHex: "#F8EAD4")
        ]
    )

    // MARK: S4. Workshop (Ivory Bench Tickets ↔ Enamel Night)
    public static let workshop = AppTheme(
        id: "workshop",
        name: "Workshop",
        tagline: "Cobalt enamel and squared bench tickets",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            customTitleFontName: "SpaceGroteskLight-SemiBold", customBodyFontName: "Geist",
            titleWeightValue: 650, titleTracking: -0.025,
            materialStyle: .cleanFlat,
            panelCornerRadius: 2, cardCornerRadius: 2, controlCornerRadius: 2,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .ticketMark, borderStyle: .solid, shadowStyle: .crispOffset
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#141D38", backdropOpacity: 0.26, backdropOpaqueHex: "#E4E2D8",
            panelSurfaceHex: "#FFFCF0", panelHeaderHex: "#F1EEE3", inputBackgroundHex: "#F4F1E6",
            subtleFillHex: "#EAE6D9", borderHex: "#827F74", strongBorderHex: "#475064",
            textPrimaryHex: "#18202B", textSecondaryHex: "#475064", textTertiaryHex: "#6D7588",
            accentHex: "#213D9A", accentTextHex: "#FFFFFF", iconAccentHex: "#213D9A",
            glassTintHex: "#FFFCF0", gridDotHex: "#2847AD", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0B0E14", backdropOpacity: 0.54, backdropOpaqueHex: "#131820",
            panelSurfaceHex: "#29313C", panelHeaderHex: "#202732", inputBackgroundHex: "#1A2029",
            subtleFillHex: "#202732", borderHex: "#82867E", strongBorderHex: "#CBD0CB",
            textPrimaryHex: "#FAF1D9", textSecondaryHex: "#CBD0CB", textTertiaryHex: "#9BA19D",
            accentHex: "#A9BFFD", accentTextHex: "#172336", iconAccentHex: "#A9BFFD",
            glassTintHex: "#29313C", gridDotHex: "#D6BE7D", shadowOpacity: 0.52
        ),
        cardPresets: [
            CardColorPreset(id: "ws-ticket", name: "Ticket", backgroundHex: "#FFFCF0", foregroundHex: "#18202B", darkBackgroundHex: "#29313C", darkForegroundHex: "#FAF1D9"),
            CardColorPreset(id: "ws-bench", name: "Bench", backgroundHex: "#F1EEE3", foregroundHex: "#18202B", darkBackgroundHex: "#202732", darkForegroundHex: "#FAF1D9"),
            CardColorPreset(id: "ws-enamel", name: "Enamel", backgroundHex: "#E5EBFA", foregroundHex: "#132461", darkBackgroundHex: "#202D54", darkForegroundHex: "#ECF1FF"),
            CardColorPreset(id: "ws-ochre", name: "Register", backgroundHex: "#FAF2D6", foregroundHex: "#47370A", darkBackgroundHex: "#3C331C", darkForegroundHex: "#FBF3DA")
        ]
    )

    // MARK: S5. Kiln (Celadon Stoneware ↔ Iron Glaze)
    public static let kiln = AppTheme(
        id: "kiln",
        name: "Kiln",
        tagline: "Glazed stoneware with an exposed clay foot",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .rounded,
            customTitleFontName: "Newsreader 16pt 18pt", customBodyFontName: "Nunito ExtraLight",
            titleWeightValue: 500, titleTracking: -0.015,
            materialStyle: .cleanFlat,
            panelCornerRadius: 17, cardCornerRadius: 17, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .keycapBevel, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1D2921", backdropOpacity: 0.24, backdropOpaqueHex: "#E9E8DC",
            panelSurfaceHex: "#F8F7ED", panelHeaderHex: "#E0E8DC", inputBackgroundHex: "#EEF1E5",
            subtleFillHex: "#E6ECE1", borderHex: "#939A86", strongBorderHex: "#4E5C50",
            textPrimaryHex: "#26362C", textSecondaryHex: "#4E5C50", textTertiaryHex: "#738073",
            accentHex: "#316149", accentTextHex: "#FFFFFF", iconAccentHex: "#316149",
            glassTintHex: "#F8F7ED", gridDotHex: "#255E47", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#14110F", backdropOpacity: 0.52, backdropOpaqueHex: "#211D1A",
            panelSurfaceHex: "#3A3029", panelHeaderHex: "#302822", inputBackgroundHex: "#28221D",
            subtleFillHex: "#302822", borderHex: "#8D7969", strongBorderHex: "#D9C7B5",
            textPrimaryHex: "#FAF1DF", textSecondaryHex: "#D9C7B5", textTertiaryHex: "#AE9B89",
            accentHex: "#EDB580", accentTextHex: "#321D0F", iconAccentHex: "#EDB580",
            glassTintHex: "#3A3029", gridDotHex: "#F4CB8F", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "kiln-stone", name: "Stoneware", backgroundHex: "#F8F7ED", foregroundHex: "#26362C", darkBackgroundHex: "#3A3029", darkForegroundHex: "#FAF1DF"),
            CardColorPreset(id: "kiln-celadon", name: "Celadon", backgroundHex: "#E0E8DC", foregroundHex: "#223328", darkBackgroundHex: "#2B3830", darkForegroundHex: "#EEF5EC"),
            CardColorPreset(id: "kiln-clay", name: "Clay", backgroundHex: "#F3E7DA", foregroundHex: "#472C1A", darkBackgroundHex: "#473324", darkForegroundHex: "#FAEFE2"),
            CardColorPreset(id: "kiln-iron", name: "Iron Glaze", backgroundHex: "#3A3029", foregroundHex: "#FAF1DF", darkBackgroundHex: "#26201B", darkForegroundHex: "#FAF1DF")
        ]
    )

    // MARK: S6. Diazo (Blueline Drawing ↔ Prussian Blueprint)
    public static let diazo = AppTheme(
        id: "diazo",
        name: "Diazo",
        tagline: "A print pulled from the drafting table",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            customTitleFontName: "SpaceGroteskLight-SemiBold", customBodyFontName: "Geist",
            titleWeightValue: 650, titleTracking: -0.02,
            materialStyle: .cleanFlat,
            panelCornerRadius: 3, cardCornerRadius: 3, controlCornerRadius: 3,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .draftingSheet, borderStyle: .solid, shadowStyle: .crispOffset
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#10233D", backdropOpacity: 0.25, backdropOpaqueHex: "#E8F1ED",
            panelSurfaceHex: "#F6FAF5", panelHeaderHex: "#DCE9E6", inputBackgroundHex: "#EBF3EF",
            subtleFillHex: "#E2EEEA", borderHex: "#8CA5B1", strongBorderHex: "#3A536B",
            textPrimaryHex: "#142D4D", textSecondaryHex: "#3A536B", textTertiaryHex: "#627A91",
            accentHex: "#184E8F", accentTextHex: "#FFFFFF", iconAccentHex: "#184E8F",
            glassTintHex: "#F6FAF5", gridDotHex: "#174B8E", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#081C33", backdropOpacity: 0.54, backdropOpaqueHex: "#123865",
            panelSurfaceHex: "#163D6A", panelHeaderHex: "#123054", inputBackgroundHex: "#0F2B4B",
            subtleFillHex: "#123054", borderHex: "#6B9ABB", strongBorderHex: "#BFDBFF",
            textPrimaryHex: "#EDF5FF", textSecondaryHex: "#BFDBFF", textTertiaryHex: "#8FB6DF",
            accentHex: "#99D4FF", accentTextHex: "#102D4C", iconAccentHex: "#99D4FF",
            glassTintHex: "#163D6A", gridDotHex: "#B6F5E8", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "diazo-sheet", name: "Blueline", backgroundHex: "#F6FAF5", foregroundHex: "#142D4D", darkBackgroundHex: "#163D6A", darkForegroundHex: "#EDF5FF"),
            CardColorPreset(id: "diazo-vellum", name: "Drafting", backgroundHex: "#DCE9E6", foregroundHex: "#142D4D", darkBackgroundHex: "#123054", darkForegroundHex: "#EDF5FF"),
            CardColorPreset(id: "diazo-cyan", name: "Cyanotype", backgroundHex: "#DFEEFC", foregroundHex: "#0E2E54", darkBackgroundHex: "#1A4A7C", darkForegroundHex: "#F0F7FF"),
            CardColorPreset(id: "diazo-prussian", name: "Prussian", backgroundHex: "#163D6A", foregroundHex: "#EDF5FF", darkBackgroundHex: "#0E2A4A", darkForegroundHex: "#EDF5FF")
        ]
    )

    // MARK: S7. Darkroom (White Contact Print ↔ Graphite Mount)
    public static let darkroom = AppTheme(
        id: "darkroom",
        name: "Darkroom",
        tagline: "A contact print in a slide mount",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            customTitleFontName: "Geist", customBodyFontName: "Geist",
            titleWeightValue: 700, titleTracking: -0.03,
            materialStyle: .cleanFlat,
            panelCornerRadius: 2, cardCornerRadius: 2, controlCornerRadius: 2,
            borderWidth: 2.5, prefersGlassChrome: false,
            cardFrameStyle: .photoMount, borderStyle: .solid, shadowStyle: .none
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#191A19", backdropOpacity: 0.28, backdropOpaqueHex: "#DDDEDA",
            panelSurfaceHex: "#FFFEF8", panelHeaderHex: "#EEEEEA", inputBackgroundHex: "#F3F3EE",
            subtleFillHex: "#EAEAE4", borderHex: "#262726", strongBorderHex: "#191A19",
            textPrimaryHex: "#191A19", textSecondaryHex: "#565750", textTertiaryHex: "#7A7B73",
            accentHex: "#343A43", accentTextHex: "#FFFFFF", iconAccentHex: "#343A43",
            glassTintHex: "#FFFEF8", gridDotHex: "#005FA5", shadowOpacity: 0.10
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0A0B0B", backdropOpacity: 0.56, backdropOpaqueHex: "#151616",
            panelSurfaceHex: "#343637", panelHeaderHex: "#252627", inputBackgroundHex: "#1E2020",
            subtleFillHex: "#252627", borderHex: "#A6A8A0", strongBorderHex: "#F0F0E8",
            textPrimaryHex: "#F7F7F2", textSecondaryHex: "#C4C5BF", textTertiaryHex: "#969891",
            accentHex: "#F0F0E8", accentTextHex: "#222424", iconAccentHex: "#8BCFFF",
            glassTintHex: "#343637", gridDotHex: "#8BCFFF", shadowOpacity: 0.42
        ),
        cardPresets: [
            CardColorPreset(id: "dr-print", name: "Print", backgroundHex: "#FFFEF8", foregroundHex: "#191A19", darkBackgroundHex: "#343637", darkForegroundHex: "#F7F7F2"),
            CardColorPreset(id: "dr-matte", name: "Matte", backgroundHex: "#EEEEEA", foregroundHex: "#191A19", darkBackgroundHex: "#252627", darkForegroundHex: "#F7F7F2"),
            CardColorPreset(id: "dr-silver", name: "Halide", backgroundHex: "#E6ECEF", foregroundHex: "#162630", darkBackgroundHex: "#23303A", darkForegroundHex: "#EFF6FA"),
            CardColorPreset(id: "dr-tray", name: "Tray", backgroundHex: "#252627", foregroundHex: "#F7F7F2", darkBackgroundHex: "#171819", darkForegroundHex: "#F7F7F2")
        ]
    )

    // MARK: S8. E-Paper (Archival Paper Stock ↔ Charcoal Ink)
    public static let epaper = AppTheme(
        id: "epaper",
        name: "E-Paper",
        tagline: "Two inks and room to read",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .serif,
            customTitleFontName: "Newsreader 16pt 18pt", customBodyFontName: "Newsreader 16pt 18pt",
            titleWeightValue: 500, titleTracking: -0.015,
            materialStyle: .tactilePaper,
            panelCornerRadius: 0, cardCornerRadius: 0, controlCornerRadius: 0,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .standard, borderStyle: .solid, shadowStyle: .none
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1A1A1A", backdropOpacity: 0.24, backdropOpaqueHex: "#E5E5E5",
            panelSurfaceHex: "#FBFBFB", panelHeaderHex: "#F2F2F2", inputBackgroundHex: "#F4F4F4",
            subtleFillHex: "#EFEFEF", borderHex: "#949494", strongBorderHex: "#222222",
            textPrimaryHex: "#222222", textSecondaryHex: "#535353", textTertiaryHex: "#767676",
            accentHex: "#222222", accentTextHex: "#FBFBFB", iconAccentHex: "#222222",
            glassTintHex: "#FBFBFB", gridDotHex: "#222222", shadowOpacity: 0.06
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0D0D0D", backdropOpacity: 0.56, backdropOpaqueHex: "#1B1B1B",
            panelSurfaceHex: "#292929", panelHeaderHex: "#252525", inputBackgroundHex: "#1F1F1F",
            subtleFillHex: "#232323", borderHex: "#727272", strongBorderHex: "#ECECEC",
            textPrimaryHex: "#ECECEC", textSecondaryHex: "#B7B7B7", textTertiaryHex: "#8C8C8C",
            accentHex: "#ECECEC", accentTextHex: "#252525", iconAccentHex: "#ECECEC",
            glassTintHex: "#292929", gridDotHex: "#ECECEC", shadowOpacity: 0.36
        ),
        cardPresets: [
            CardColorPreset(id: "ep-white", name: "Stock", backgroundHex: "#FBFBFB", foregroundHex: "#222222", darkBackgroundHex: "#292929", darkForegroundHex: "#ECECEC"),
            CardColorPreset(id: "ep-news", name: "Folio", backgroundHex: "#F0F0F0", foregroundHex: "#222222", darkBackgroundHex: "#222222", darkForegroundHex: "#ECECEC"),
            CardColorPreset(id: "ep-slate", name: "Graphite", backgroundHex: "#E4E4E4", foregroundHex: "#1A1A1A", darkBackgroundHex: "#333333", darkForegroundHex: "#F2F2F2"),
            CardColorPreset(id: "ep-ink", name: "Charcoal", backgroundHex: "#262626", foregroundHex: "#ECECEC", darkBackgroundHex: "#191919", darkForegroundHex: "#ECECEC")
        ]
    )

    // MARK: S9. Keycap (Cream & Strawberry ↔ Berry & Cocoa)
    public static let keycap = AppTheme(
        id: "keycap",
        name: "Keycap",
        tagline: "A desk built from sculpted keys",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .rounded,
            customTitleFontName: "SpaceGroteskLight-SemiBold", customBodyFontName: "Nunito ExtraLight",
            titleWeightValue: 650, titleTracking: -0.02,
            materialStyle: .cleanFlat,
            panelCornerRadius: 12, cardCornerRadius: 12, controlCornerRadius: 8,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .keycapBevel, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#2D182F", backdropOpacity: 0.24, backdropOpaqueHex: "#EACADB",
            panelSurfaceHex: "#FFF5E9", panelHeaderHex: "#FAE6EE", inputBackgroundHex: "#FBF0F4",
            subtleFillHex: "#F7E4EC", borderHex: "#8F607B", strongBorderHex: "#65415B",
            textPrimaryHex: "#39203B", textSecondaryHex: "#65415B", textTertiaryHex: "#8A627E",
            accentHex: "#832250", accentTextHex: "#FFF8F2", iconAccentHex: "#832250",
            glassTintHex: "#FFF5E9", gridDotHex: "#832250", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#140D19", backdropOpacity: 0.52, backdropOpaqueHex: "#26192D",
            panelSurfaceHex: "#462F46", panelHeaderHex: "#38253C", inputBackgroundHex: "#2E1E33",
            subtleFillHex: "#38253C", borderHex: "#A7839E", strongBorderHex: "#E6CBDD",
            textPrimaryHex: "#FFF3E8", textSecondaryHex: "#E6CBDD", textTertiaryHex: "#BA9BB1",
            accentHex: "#FFB8D8", accentTextHex: "#3C1C32", iconAccentHex: "#FFB8D8",
            glassTintHex: "#462F46", gridDotHex: "#96DBFF", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "kc-cream", name: "Cream", backgroundHex: "#FFF5E9", foregroundHex: "#39203B", darkBackgroundHex: "#462F46", darkForegroundHex: "#FFF3E8"),
            CardColorPreset(id: "kc-berry", name: "Strawberry", backgroundHex: "#FBDCE9", foregroundHex: "#3D172B", darkBackgroundHex: "#542C48", darkForegroundHex: "#FFF0F6"),
            CardColorPreset(id: "kc-butter", name: "Butter", backgroundHex: "#FFF0C5", foregroundHex: "#3D2B0D", darkBackgroundHex: "#4B382C", darkForegroundHex: "#FFF4DC"),
            CardColorPreset(id: "kc-cocoa", name: "Cocoa", backgroundHex: "#462F46", foregroundHex: "#FFF3E8", darkBackgroundHex: "#301E33", darkForegroundHex: "#FFF3E8")
        ]
    )

    // MARK: S10. Deco (Oyster & Pale Brass ↔ Bottle Green & Brass)
    public static let deco = AppTheme(
        id: "deco",
        name: "Deco",
        tagline: "Stepped brass frames and tall lettering",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system,
            customTitleFontName: "Cinzel-SemiBold", customBodyFontName: "Geist",
            titleWeightValue: 600, titleTracking: 0.01,
            materialStyle: .cleanFlat,
            panelCornerRadius: 4, cardCornerRadius: 4, controlCornerRadius: 4,
            borderWidth: 1.25, prefersGlassChrome: false,
            cardFrameStyle: .decoDouble, borderStyle: .double, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#122620", backdropOpacity: 0.25, backdropOpaqueHex: "#E8E3CE",
            panelSurfaceHex: "#FFFCED", panelHeaderHex: "#F5F1E4", inputBackgroundHex: "#F7F3E4",
            subtleFillHex: "#EFEAD6", borderHex: "#827243", strongBorderHex: "#594215",
            textPrimaryHex: "#17312A", textSecondaryHex: "#4D5B4D", textTertiaryHex: "#717E70",
            accentHex: "#594215", accentTextHex: "#FFFCF0", iconAccentHex: "#594215",
            glassTintHex: "#FFFCED", gridDotHex: "#827243", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#071615", backdropOpacity: 0.54, backdropOpaqueHex: "#0C2524",
            panelSurfaceHex: "#203B35", panelHeaderHex: "#17312E", inputBackgroundHex: "#132927",
            subtleFillHex: "#17312E", borderHex: "#AF995D", strongBorderHex: "#F3D595",
            textPrimaryHex: "#FFF2D7", textSecondaryHex: "#D7CFAE", textTertiaryHex: "#A49E82",
            accentHex: "#F3D595", accentTextHex: "#262716", iconAccentHex: "#F3D595",
            glassTintHex: "#203B35", gridDotHex: "#F3D595", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "deco-oyster", name: "Oyster", backgroundHex: "#FFFCED", foregroundHex: "#17312A", darkBackgroundHex: "#203B35", darkForegroundHex: "#FFF2D7"),
            CardColorPreset(id: "deco-champagne", name: "Champagne", backgroundHex: "#F5F1E4", foregroundHex: "#17312A", darkBackgroundHex: "#29443D", darkForegroundHex: "#FFF2D7"),
            CardColorPreset(id: "deco-jade", name: "Emerald", backgroundHex: "#E4EFEA", foregroundHex: "#113026", darkBackgroundHex: "#183931", darkForegroundHex: "#ECF8F2"),
            CardColorPreset(id: "deco-bottle", name: "Bottle", backgroundHex: "#203B35", foregroundHex: "#FFF2D7", darkBackgroundHex: "#122624", darkForegroundHex: "#FFF2D7")
        ]
    )

    // MARK: S11. Phosphor (Putty Display Glass ↔ Mint CRT)
    public static let phosphor = AppTheme(
        id: "phosphor",
        name: "Phosphor",
        tagline: "The quiet edge of a terminal screen",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .monospaced, bodyFont: .system,
            customTitleFontName: "JetBrainsMono-Bold", customBodyFontName: "Geist",
            titleWeightValue: 700, titleTracking: -0.01,
            materialStyle: .crtPhosphor,
            panelCornerRadius: 8, cardCornerRadius: 8, controlCornerRadius: 6,
            borderWidth: 1.1, prefersGlassChrome: false,
            cardFrameStyle: .recessedBay, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#13211B", backdropOpacity: 0.25, backdropOpaqueHex: "#D6DBCE",
            panelSurfaceHex: "#ECF2E2", panelHeaderHex: "#DFE5D8", inputBackgroundHex: "#E5ECDB",
            subtleFillHex: "#DFE5D8", borderHex: "#819484", strongBorderHex: "#43554A",
            textPrimaryHex: "#172A22", textSecondaryHex: "#43554A", textTertiaryHex: "#697B70",
            accentHex: "#24583E", accentTextHex: "#F6F9EA", iconAccentHex: "#24583E",
            glassTintHex: "#ECF2E2", gridDotHex: "#24583E", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0A0F0E", backdropOpacity: 0.56, backdropOpaqueHex: "#151C1A",
            panelSurfaceHex: "#162720", panelHeaderHex: "#202B26", inputBackgroundHex: "#12201A",
            subtleFillHex: "#1B2A23", borderHex: "#668476", strongBorderHex: "#A3E9AE",
            textPrimaryHex: "#D4F6D7", textSecondaryHex: "#ADCAB5", textTertiaryHex: "#7FA08A",
            accentHex: "#A3E9AE", accentTextHex: "#10271B", iconAccentHex: "#A3E9AE",
            glassTintHex: "#162720", gridDotHex: "#A3E9AE", glowHex: "#A3E9AE", shadowOpacity: 0.52
        ),
        cardPresets: [
            CardColorPreset(id: "ph-glass", name: "Display", backgroundHex: "#ECF2E2", foregroundHex: "#172A22", darkBackgroundHex: "#162720", darkForegroundHex: "#D4F6D7"),
            CardColorPreset(id: "ph-putty", name: "Putty", backgroundHex: "#DFE5D8", foregroundHex: "#172A22", darkBackgroundHex: "#202B26", darkForegroundHex: "#D4F6D7"),
            CardColorPreset(id: "ph-mint", name: "Mint", backgroundHex: "#DBF2E2", foregroundHex: "#113322", darkBackgroundHex: "#183326", darkForegroundHex: "#DCFAE0"),
            CardColorPreset(id: "ph-crt", name: "CRT", backgroundHex: "#162720", foregroundHex: "#D4F6D7", darkBackgroundHex: "#101E18", darkForegroundHex: "#D4F6D7")
        ]
    )

    // MARK: S12. Pocket Arcade (Citron LCD ↔ Olive Shell)
    public static let pocketArcade = AppTheme(
        id: "pocket-arcade",
        name: "Pocket Arcade",
        tagline: "A cartridge shell around an LCD",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            customTitleFontName: "SpaceGroteskLight-SemiBold", customBodyFontName: "Geist",
            titleWeightValue: 700, titleTracking: -0.025,
            materialStyle: .cleanFlat,
            panelCornerRadius: 4, cardCornerRadius: 4, controlCornerRadius: 4,
            borderWidth: 2, prefersGlassChrome: false,
            cardFrameStyle: .steppedShell, borderStyle: .solid, shadowStyle: .none
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#211B2E", backdropOpacity: 0.26, backdropOpaqueHex: "#C8C2D1",
            panelSurfaceHex: "#E1E9AE", panelHeaderHex: "#DBD5E2", inputBackgroundHex: "#E7EEBE",
            subtleFillHex: "#D6DEC0", borderHex: "#645A70", strongBorderHex: "#47375B",
            textPrimaryHex: "#22291C", textSecondaryHex: "#404736", textTertiaryHex: "#5E6652",
            accentHex: "#47375B", accentTextHex: "#FCF5FF", iconAccentHex: "#47375B",
            glassTintHex: "#E1E9AE", gridDotHex: "#47375B", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#12101A", backdropOpacity: 0.56, backdropOpaqueHex: "#221F2A",
            panelSurfaceHex: "#2D382C", panelHeaderHex: "#342E40", inputBackgroundHex: "#232C22",
            subtleFillHex: "#2F2A3A", borderHex: "#90839B", strongBorderHex: "#D4BDEE",
            textPrimaryHex: "#F1F0D0", textSecondaryHex: "#BECAAD", textTertiaryHex: "#92A085",
            accentHex: "#D4BDEE", accentTextHex: "#2C2337", iconAccentHex: "#D4BDEE",
            glassTintHex: "#2D382C", gridDotHex: "#E2E99E", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "pa-lcd", name: "Citron LCD", backgroundHex: "#E1E9AE", foregroundHex: "#22291C", darkBackgroundHex: "#2D382C", darkForegroundHex: "#F1F0D0"),
            CardColorPreset(id: "pa-shell", name: "Lilac Shell", backgroundHex: "#EAE4F2", foregroundHex: "#2C203B", darkBackgroundHex: "#3A314A", darkForegroundHex: "#F4EEFC"),
            CardColorPreset(id: "pa-cart", name: "Cartridge", backgroundHex: "#F2F0DB", foregroundHex: "#29271B", darkBackgroundHex: "#3B3A2C", darkForegroundHex: "#F7F5DF"),
            CardColorPreset(id: "pa-night", name: "Olive", backgroundHex: "#2D382C", foregroundHex: "#F1F0D0", darkBackgroundHex: "#1F281E", darkForegroundHex: "#F1F0D0")
        ]
    )

    // MARK: S13. Herbarium (Ivory Specimen ↔ Evergreen Mount)
    public static let herbarium = AppTheme(
        id: "herbarium",
        name: "Herbarium",
        tagline: "Notes mounted like botanical specimens",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system,
            customTitleFontName: "Newsreader 16pt 18pt", customBodyFontName: "Geist",
            titleWeightValue: 500, titleTracking: -0.015,
            materialStyle: .tactilePaper,
            panelCornerRadius: 2, cardCornerRadius: 2, controlCornerRadius: 2,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .photoMount, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#192A20", backdropOpacity: 0.25, backdropOpaqueHex: "#D6DBC8",
            panelSurfaceHex: "#FFFCEF", panelHeaderHex: "#F1EFDD", inputBackgroundHex: "#F6F4E4",
            subtleFillHex: "#ECEAD7", borderHex: "#8A9980", strongBorderHex: "#4F5A4D",
            textPrimaryHex: "#243B2E", textSecondaryHex: "#4F5A4D", textTertiaryHex: "#717D6E",
            accentHex: "#345E44", accentTextHex: "#FFFEF2", iconAccentHex: "#345E44",
            glassTintHex: "#FFFCEF", gridDotHex: "#345E44", shadowOpacity: 0.12
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#081712", backdropOpacity: 0.54, backdropOpaqueHex: "#10271F",
            panelSurfaceHex: "#223A2F", panelHeaderHex: "#1D3328", inputBackgroundHex: "#182B22",
            subtleFillHex: "#1D3328", borderHex: "#71816B", strongBorderHex: "#BDCAB2",
            textPrimaryHex: "#F2F0D9", textSecondaryHex: "#BDCAB2", textTertiaryHex: "#8E9E86",
            accentHex: "#B3D89E", accentTextHex: "#182C1F", iconAccentHex: "#B3D89E",
            glassTintHex: "#223A2F", gridDotHex: "#D8E9A9", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "hb-label", name: "Specimen", backgroundHex: "#FFFCEF", foregroundHex: "#243B2E", darkBackgroundHex: "#223A2F", darkForegroundHex: "#F2F0D9"),
            CardColorPreset(id: "hb-sage", name: "Sage", backgroundHex: "#E8EDE0", foregroundHex: "#213629", darkBackgroundHex: "#293F34", darkForegroundHex: "#EEF4E6"),
            CardColorPreset(id: "hb-press", name: "Glassine", backgroundHex: "#F1EFDD", foregroundHex: "#243B2E", darkBackgroundHex: "#2D382B", darkForegroundHex: "#F2F0D9"),
            CardColorPreset(id: "hb-evergreen", name: "Evergreen", backgroundHex: "#223A2F", foregroundHex: "#F2F0D9", darkBackgroundHex: "#162A21", darkForegroundHex: "#F2F0D9")
        ]
    )

    // MARK: S14. Patchbay (Putty Rack ↔ Aubergine Console)
    public static let patchbay = AppTheme(
        id: "patchbay",
        name: "Patchbay",
        tagline: "A mixing desk for familiar tools",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .rounded,
            customTitleFontName: "SpaceGroteskLight-SemiBold", customBodyFontName: "Nunito ExtraLight",
            titleWeightValue: 700, titleTracking: -0.025,
            materialStyle: .industrialMatte,
            panelCornerRadius: 6, cardCornerRadius: 6, controlCornerRadius: 4,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .recessedBay, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#221A24", backdropOpacity: 0.25, backdropOpaqueHex: "#CCC4BA",
            panelSurfaceHex: "#F4ECE1", panelHeaderHex: "#DAD2C6", inputBackgroundHex: "#EBE2D6",
            subtleFillHex: "#E2D9CD", borderHex: "#8C7D85", strongBorderHex: "#493D4C",
            textPrimaryHex: "#302733", textSecondaryHex: "#493D4C", textTertiaryHex: "#6E6172",
            accentHex: "#603359", accentTextHex: "#FFF7ED", iconAccentHex: "#603359",
            glassTintHex: "#F4ECE1", gridDotHex: "#603359", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#110D14", backdropOpacity: 0.54, backdropOpaqueHex: "#1C1720",
            panelSurfaceHex: "#39303F", panelHeaderHex: "#2A222E", inputBackgroundHex: "#241D28",
            subtleFillHex: "#2A222E", borderHex: "#8E7D92", strongBorderHex: "#DCC9D7",
            textPrimaryHex: "#FFF1E3", textSecondaryHex: "#DCC9D7", textTertiaryHex: "#AB98A8",
            accentHex: "#EDB8E5", accentTextHex: "#322038", iconAccentHex: "#EDB8E5",
            glassTintHex: "#39303F", gridDotHex: "#FCE5A2", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "pb-chalk", name: "Chalk Bay", backgroundHex: "#F4ECE1", foregroundHex: "#302733", darkBackgroundHex: "#39303F", darkForegroundHex: "#FFF1E3"),
            CardColorPreset(id: "pb-apricot", name: "Apricot", backgroundHex: "#F6E4D6", foregroundHex: "#3D251C", darkBackgroundHex: "#47332F", darkForegroundHex: "#FDEEE3"),
            CardColorPreset(id: "pb-lilac", name: "Lilac", backgroundHex: "#ECE2F0", foregroundHex: "#33223B", darkBackgroundHex: "#40314A", darkForegroundHex: "#F7EEFA"),
            CardColorPreset(id: "pb-rack", name: "Aubergine", backgroundHex: "#39303F", foregroundHex: "#FFF1E3", darkBackgroundHex: "#261F2B", darkForegroundHex: "#FFF1E3")
        ]
    )

    // MARK: S15. Sunday Comics (Cream Newsprint ↔ Plum Late Edition)
    public static let sundayComics = AppTheme(
        id: "sunday-comics",
        name: "Sunday Comics",
        tagline: "The Sunday strip, panel by panel",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system,
            customTitleFontName: "Newsreader 16pt 18pt", customBodyFontName: "Geist",
            titleWeightValue: 650, titleTracking: -0.025,
            materialStyle: .cleanFlat,
            panelCornerRadius: 3, cardCornerRadius: 3, controlCornerRadius: 3,
            borderWidth: 2, prefersGlassChrome: false,
            cardFrameStyle: .inkedHalftone, borderStyle: .solid, shadowStyle: .crispOffset
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#242940", backdropOpacity: 0.25, backdropOpaqueHex: "#EBD9A7",
            panelSurfaceHex: "#FFF6D9", panelHeaderHex: "#FAEBC0", inputBackgroundHex: "#FCF1CF",
            subtleFillHex: "#F5E5B8", borderHex: "#303044", strongBorderHex: "#242940",
            textPrimaryHex: "#242940", textSecondaryHex: "#504B57", textTertiaryHex: "#726C7A",
            accentHex: "#992D43", accentTextHex: "#FFF6DD", iconAccentHex: "#992D43",
            glassTintHex: "#FFF6D9", gridDotHex: "#17487B", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#14101B", backdropOpacity: 0.56, backdropOpaqueHex: "#211C2A",
            panelSurfaceHex: "#403247", panelHeaderHex: "#352B41", inputBackgroundHex: "#2D2337",
            subtleFillHex: "#352B41", borderHex: "#EDD5A5", strongBorderHex: "#FFF1C9",
            textPrimaryHex: "#FFF1C9", textSecondaryHex: "#E0CDCC", textTertiaryHex: "#B59FA8",
            accentHex: "#FFA9A0", accentTextHex: "#361F31", iconAccentHex: "#FFA9A0",
            glassTintHex: "#403247", gridDotHex: "#A5E9FF", shadowOpacity: 0.52
        ),
        cardPresets: [
            CardColorPreset(id: "sc-print", name: "Newsprint", backgroundHex: "#FFF6D9", foregroundHex: "#242940", darkBackgroundHex: "#403247", darkForegroundHex: "#FFF1C9"),
            CardColorPreset(id: "sc-butter", name: "Sunday", backgroundHex: "#FAEBC0", foregroundHex: "#242940", darkBackgroundHex: "#4A3A50", darkForegroundHex: "#FFF1C9"),
            CardColorPreset(id: "sc-cherry", name: "Cherry Ink", backgroundHex: "#FCE3E6", foregroundHex: "#5E1625", darkBackgroundHex: "#522835", darkForegroundHex: "#FFECEE"),
            CardColorPreset(id: "sc-plum", name: "Late Edition", backgroundHex: "#403247", foregroundHex: "#FFF1C9", darkBackgroundHex: "#2C2233", darkForegroundHex: "#FFF1C9")
        ]
    )

    // MARK: S16. Tidepool (Pale Lagoon ↔ Deep Ocean Glass)
    public static let tidepool = AppTheme(
        id: "tidepool",
        name: "Tidepool",
        tagline: "Sea glass with a softly lit edge",
        category: .studioCraft,
        traits: ThemeStyleTraits(
            titleFont: .rounded, bodyFont: .rounded,
            customTitleFontName: "InstrumentSans-SemiBold", customBodyFontName: "Nunito ExtraLight",
            titleWeightValue: 600, titleTracking: -0.02,
            materialStyle: .cleanFlat,
            panelCornerRadius: 18, cardCornerRadius: 18, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: false,
            cardFrameStyle: .seaGlass, borderStyle: .solid, shadowStyle: .ambient
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#0E2D36", backdropOpacity: 0.24, backdropOpaqueHex: "#CBE4DE",
            panelSurfaceHex: "#EDF7EE", panelHeaderHex: "#E0EFE9", inputBackgroundHex: "#E5F3EC",
            subtleFillHex: "#DCEDE6", borderHex: "#699795", strongBorderHex: "#355D5E",
            textPrimaryHex: "#143B43", textSecondaryHex: "#355D5E", textTertiaryHex: "#5A8082",
            accentHex: "#10585F", accentTextHex: "#F8FFF3", iconAccentHex: "#10585F",
            glassTintHex: "#EDF7EE", gridDotHex: "#10585F", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#071822", backdropOpacity: 0.54, backdropOpaqueHex: "#0D2634",
            panelSurfaceHex: "#1B4350", panelHeaderHex: "#173745", inputBackgroundHex: "#122F3C",
            subtleFillHex: "#173745", borderHex: "#6B9C9E", strongBorderHex: "#C1DED8",
            textPrimaryHex: "#F3FBEF", textSecondaryHex: "#C1DED8", textTertiaryHex: "#8FB2AE",
            accentHex: "#A1F1DE", accentTextHex: "#123840", iconAccentHex: "#A1F1DE",
            glassTintHex: "#1B4350", gridDotHex: "#FAD799", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "tp-lagoon", name: "Lagoon", backgroundHex: "#EDF7EE", foregroundHex: "#143B43", darkBackgroundHex: "#1B4350", darkForegroundHex: "#F3FBEF"),
            CardColorPreset(id: "tp-mist", name: "Sea Mist", backgroundHex: "#E0EFE9", foregroundHex: "#143B43", darkBackgroundHex: "#1F4B57", darkForegroundHex: "#F3FBEF"),
            CardColorPreset(id: "tp-kelp", name: "Tide", backgroundHex: "#DDF0F4", foregroundHex: "#103542", darkBackgroundHex: "#183B4A", darkForegroundHex: "#EAF8FB"),
            CardColorPreset(id: "tp-deep", name: "Deep Ocean", backgroundHex: "#1B4350", foregroundHex: "#F3FBEF", darkBackgroundHex: "#112D38", darkForegroundHex: "#F3FBEF")
        ]
    )
}

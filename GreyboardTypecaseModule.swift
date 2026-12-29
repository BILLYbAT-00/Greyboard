import Cocoa
import ApplicationServices
import QuartzCore
import Metal

// MARK: - Auto-Synced Version Constant
enum GreyboardVersion {
    static let current = "2.17.38" // @auto-version

    static var isCrystalGeneration: Bool {
        let parts = current.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else { return false }
        return parts[0] > 1 || parts[1] >= 26
    }

    static var editionName: String {
        isCrystalGeneration ? "Liquid" : "Frost"
    }
}

// MARK: - Symbol Data Model
struct GreyboardGlyphItem: Hashable {
    let symbol: String
    let name: String
    let category: String
    let keywords: String
    let codepoint: String
}

enum GreyboardTypecaseCatalog {
    static let categories: [(id: String, icon: String, title: String)] = [
        ("frequent", "★", "Pinned & Recent"),
        ("math", "∑", "Math & Greek"),
        ("arrows", "→", "Arrows & Logic"),
        ("punct", "—", "Punctuation"),
        ("currency", "₹", "Currency"),
        ("latin", "é", "Latin & Accents"),
        ("mac", "⌘", "Mac & Keys"),
        ("scripts", "ⁿ", "Super & Sub"),
        ("marks", "✓", "Marks & Shapes")
    ]

    static let all: [GreyboardGlyphItem] = [
        // Math, Physics & Greek
        GreyboardGlyphItem(symbol: "ℏ", name: "Reduced Planck Constant (hbar)", category: "math", keywords: "hbar planck quantum physics constant h", codepoint: "U+210F"),
        GreyboardGlyphItem(symbol: "α", name: "Greek Small Alpha", category: "math", keywords: "alpha greek math angle", codepoint: "U+03B1"),
        GreyboardGlyphItem(symbol: "β", name: "Greek Small Beta", category: "math", keywords: "beta greek math", codepoint: "U+03B2"),
        GreyboardGlyphItem(symbol: "γ", name: "Greek Small Gamma", category: "math", keywords: "gamma greek photon lorentz", codepoint: "U+03B3"),
        GreyboardGlyphItem(symbol: "δ", name: "Greek Small Delta", category: "math", keywords: "delta variation dirac kronecker", codepoint: "U+03B4"),
        GreyboardGlyphItem(symbol: "ε", name: "Greek Small Epsilon", category: "math", keywords: "epsilon permittivity small", codepoint: "U+03B5"),
        GreyboardGlyphItem(symbol: "ζ", name: "Greek Small Zeta", category: "math", keywords: "zeta riemann damping", codepoint: "U+03B6"),
        GreyboardGlyphItem(symbol: "η", name: "Greek Small Eta", category: "math", keywords: "eta efficiency viscosity", codepoint: "U+03B7"),
        GreyboardGlyphItem(symbol: "θ", name: "Greek Small Theta", category: "math", keywords: "theta angle phase", codepoint: "U+03B8"),
        GreyboardGlyphItem(symbol: "κ", name: "Greek Small Kappa", category: "math", keywords: "kappa curvature dielectric", codepoint: "U+03BA"),
        GreyboardGlyphItem(symbol: "λ", name: "Greek Small Lambda", category: "math", keywords: "lambda wavelength eigenvalue", codepoint: "U+03BB"),
        GreyboardGlyphItem(symbol: "μ", name: "Greek Small Mu", category: "math", keywords: "mu micro magnetic permeability", codepoint: "U+03BC"),
        GreyboardGlyphItem(symbol: "ν", name: "Greek Small Nu", category: "math", keywords: "nu frequency neutrino", codepoint: "U+03BD"),
        GreyboardGlyphItem(symbol: "ξ", name: "Greek Small Xi", category: "math", keywords: "xi coherence", codepoint: "U+03BE"),
        GreyboardGlyphItem(symbol: "π", name: "Greek Small Pi", category: "math", keywords: "pi circle 3.14", codepoint: "U+03C0"),
        GreyboardGlyphItem(symbol: "ρ", name: "Greek Small Rho", category: "math", keywords: "rho density resistivity", codepoint: "U+03C1"),
        GreyboardGlyphItem(symbol: "σ", name: "Greek Small Sigma", category: "math", keywords: "sigma pauli conductivity std", codepoint: "U+03C3"),
        GreyboardGlyphItem(symbol: "τ", name: "Greek Small Tau", category: "math", keywords: "tau torque proper time", codepoint: "U+03C4"),
        GreyboardGlyphItem(symbol: "φ", name: "Greek Small Phi", category: "math", keywords: "phi phase golden flux", codepoint: "U+03C6"),
        GreyboardGlyphItem(symbol: "χ", name: "Greek Small Chi", category: "math", keywords: "chi susceptibility", codepoint: "U+03C7"),
        GreyboardGlyphItem(symbol: "ψ", name: "Greek Small Psi", category: "math", keywords: "psi wavefunction quantum state", codepoint: "U+03C8"),
        GreyboardGlyphItem(symbol: "ω", name: "Greek Small Omega", category: "math", keywords: "omega angular frequency", codepoint: "U+03C9"),
        GreyboardGlyphItem(symbol: "Γ", name: "Greek Capital Gamma", category: "math", keywords: "gamma function", codepoint: "U+0393"),
        GreyboardGlyphItem(symbol: "Δ", name: "Greek Capital Delta", category: "math", keywords: "delta change difference laplacian", codepoint: "U+0394"),
        GreyboardGlyphItem(symbol: "Θ", name: "Greek Capital Theta", category: "math", keywords: "theta capital", codepoint: "U+0398"),
        GreyboardGlyphItem(symbol: "Λ", name: "Greek Capital Lambda", category: "math", keywords: "lambda cosmological matrix", codepoint: "U+039B"),
        GreyboardGlyphItem(symbol: "Π", name: "Greek Capital Pi", category: "math", keywords: "pi product capital", codepoint: "U+03A0"),
        GreyboardGlyphItem(symbol: "Σ", name: "Greek Capital Sigma", category: "math", keywords: "sigma sum summation", codepoint: "U+03A3"),
        GreyboardGlyphItem(symbol: "Φ", name: "Greek Capital Phi", category: "math", keywords: "phi flux capital", codepoint: "U+03A6"),
        GreyboardGlyphItem(symbol: "Ψ", name: "Greek Capital Psi", category: "math", keywords: "psi wavefunction capital", codepoint: "U+03A8"),
        GreyboardGlyphItem(symbol: "Ω", name: "Greek Capital Omega", category: "math", keywords: "omega ohm solid angle", codepoint: "U+03A9"),
        GreyboardGlyphItem(symbol: "∂", name: "Partial Differential", category: "math", keywords: "partial derivative del", codepoint: "U+2202"),
        GreyboardGlyphItem(symbol: "∇", name: "Nabla / Del Operator", category: "math", keywords: "nabla del gradient divergence curl", codepoint: "U+2207"),
        GreyboardGlyphItem(symbol: "∫", name: "Integral", category: "math", keywords: "integral calculus", codepoint: "U+222B"),
        GreyboardGlyphItem(symbol: "∬", name: "Double Integral", category: "math", keywords: "double integral surface", codepoint: "U+222C"),
        GreyboardGlyphItem(symbol: "∭", name: "Triple Integral", category: "math", keywords: "triple integral volume", codepoint: "U+222D"),
        GreyboardGlyphItem(symbol: "∮", name: "Contour Integral", category: "math", keywords: "contour closed integral loop", codepoint: "U+222E"),
        GreyboardGlyphItem(symbol: "∑", name: "N-Ary Summation", category: "math", keywords: "sum series sigma", codepoint: "U+2211"),
        GreyboardGlyphItem(symbol: "∏", name: "N-Ary Product", category: "math", keywords: "product pi multiply", codepoint: "U+220F"),
        GreyboardGlyphItem(symbol: "√", name: "Square Root", category: "math", keywords: "sqrt root radical", codepoint: "U+221A"),
        GreyboardGlyphItem(symbol: "∛", name: "Cube Root", category: "math", keywords: "cube root", codepoint: "U+221B"),
        GreyboardGlyphItem(symbol: "∞", name: "Infinity", category: "math", keywords: "infinity inf", codepoint: "U+221E"),
        GreyboardGlyphItem(symbol: "±", name: "Plus-Minus Sign", category: "math", keywords: "plus minus +- error", codepoint: "U+00B1"),
        GreyboardGlyphItem(symbol: "∓", name: "Minus-Plus Sign", category: "math", keywords: "minus plus -+", codepoint: "U+2213"),
        GreyboardGlyphItem(symbol: "×", name: "Multiplication Sign", category: "math", keywords: "times cross multiply x", codepoint: "U+00D7"),
        GreyboardGlyphItem(symbol: "÷", name: "Division Sign", category: "math", keywords: "divide division", codepoint: "U+00F7"),
        GreyboardGlyphItem(symbol: "·", name: "Middle Dot / Dot Product", category: "math", keywords: "dot scalar multiply", codepoint: "U+00B7"),
        GreyboardGlyphItem(symbol: "∗", name: "Asterisk Operator / Convolution", category: "math", keywords: "star asterisk convolution", codepoint: "U+2217"),
        GreyboardGlyphItem(symbol: "∘", name: "Ring Operator / Composition", category: "math", keywords: "compose ring function", codepoint: "U+2218"),
        GreyboardGlyphItem(symbol: "⊗", name: "Tensor Product", category: "math", keywords: "tensor otimes kronecker", codepoint: "U+2297"),
        GreyboardGlyphItem(symbol: "⊕", name: "Direct Sum", category: "math", keywords: "oplus direct sum xor", codepoint: "U+2295"),
        GreyboardGlyphItem(symbol: "≈", name: "Almost Equal To", category: "math", keywords: "approx ~= approximately", codepoint: "U+2248"),
        GreyboardGlyphItem(symbol: "≠", name: "Not Equal To", category: "math", keywords: "not equal != neq", codepoint: "U+2260"),
        GreyboardGlyphItem(symbol: "≡", name: "Identical To / Congruent", category: "math", keywords: "identical equivalent mod ===", codepoint: "U+2261"),
        GreyboardGlyphItem(symbol: "≃", name: "Asymptotically Equal To", category: "math", keywords: "asymptotic similar equal", codepoint: "U+2243"),
        GreyboardGlyphItem(symbol: "≅", name: "Approximately Equal / Isomorphic", category: "math", keywords: "congruent isomorphic", codepoint: "U+2245"),
        GreyboardGlyphItem(symbol: "≜", name: "Delta Equal To (Defined As)", category: "math", keywords: "defined equal delta", codepoint: "U+225C"),
        GreyboardGlyphItem(symbol: "≔", name: "Colon Equals (Assignment)", category: "math", keywords: "colon equals define :=", codepoint: "U+2254"),
        GreyboardGlyphItem(symbol: "∝", name: "Proportional To", category: "math", keywords: "proportional varies", codepoint: "U+221D"),
        GreyboardGlyphItem(symbol: "≤", name: "Less-Than or Equal To", category: "math", keywords: "less equal <= leq", codepoint: "U+2264"),
        GreyboardGlyphItem(symbol: "≥", name: "Greater-Than or Equal To", category: "math", keywords: "greater equal >= geq", codepoint: "U+2265"),
        GreyboardGlyphItem(symbol: "≪", name: "Much Less-Than", category: "math", keywords: "much less <<", codepoint: "U+226A"),
        GreyboardGlyphItem(symbol: "≫", name: "Much Greater-Than", category: "math", keywords: "much greater >>", codepoint: "U+226B"),
        GreyboardGlyphItem(symbol: "≲", name: "Less-Than or Equivalent To", category: "math", keywords: "less equivalent order", codepoint: "U+2272"),
        GreyboardGlyphItem(symbol: "≳", name: "Greater-Than or Equivalent To", category: "math", keywords: "greater equivalent order", codepoint: "U+2273"),
        GreyboardGlyphItem(symbol: "∈", name: "Element Of", category: "math", keywords: "in element set member", codepoint: "U+2208"),
        GreyboardGlyphItem(symbol: "∉", name: "Not an Element Of", category: "math", keywords: "not in element set", codepoint: "U+2209"),
        GreyboardGlyphItem(symbol: "⊂", name: "Subset Of", category: "math", keywords: "subset set", codepoint: "U+2282"),
        GreyboardGlyphItem(symbol: "⊆", name: "Subset of or Equal To", category: "math", keywords: "subset equal", codepoint: "U+2286"),
        GreyboardGlyphItem(symbol: "∪", name: "Set Union", category: "math", keywords: "union cup or", codepoint: "U+222A"),
        GreyboardGlyphItem(symbol: "∩", name: "Set Intersection", category: "math", keywords: "intersection cap and", codepoint: "U+2229"),
        GreyboardGlyphItem(symbol: "∅", name: "Empty Set", category: "math", keywords: "empty null void set", codepoint: "U+2205"),
        GreyboardGlyphItem(symbol: "∀", name: "For All", category: "math", keywords: "for all universal quantifier", codepoint: "U+2200"),
        GreyboardGlyphItem(symbol: "∃", name: "There Exists", category: "math", keywords: "exists existential", codepoint: "U+2203"),
        GreyboardGlyphItem(symbol: "ℝ", name: "Real Numbers", category: "math", keywords: "real numbers set r", codepoint: "U+211D"),
        GreyboardGlyphItem(symbol: "ℂ", name: "Complex Numbers", category: "math", keywords: "complex numbers set c", codepoint: "U+2102"),
        GreyboardGlyphItem(symbol: "ℤ", name: "Integers", category: "math", keywords: "integers set z", codepoint: "U+2124"),
        GreyboardGlyphItem(symbol: "ℕ", name: "Natural Numbers", category: "math", keywords: "natural numbers set n", codepoint: "U+2115"),
        GreyboardGlyphItem(symbol: "⟨", name: "Left Angle Bracket (Bra)", category: "math", keywords: "bra ket angle bracket dirac", codepoint: "U+27E8"),
        GreyboardGlyphItem(symbol: "⟩", name: "Right Angle Bracket (Ket)", category: "math", keywords: "ket bra angle bracket dirac", codepoint: "U+27E9"),
        GreyboardGlyphItem(symbol: "⌈", name: "Left Ceiling", category: "math", keywords: "ceil ceiling bracket", codepoint: "U+2308"),
        GreyboardGlyphItem(symbol: "⌉", name: "Right Ceiling", category: "math", keywords: "ceil ceiling bracket", codepoint: "U+2309"),
        GreyboardGlyphItem(symbol: "⌊", name: "Left Floor", category: "math", keywords: "floor bracket", codepoint: "U+230A"),
        GreyboardGlyphItem(symbol: "⌋", name: "Right Floor", category: "math", keywords: "floor bracket", codepoint: "U+230B"),
        GreyboardGlyphItem(symbol: "†", name: "Dagger / Hermitian Conjugate", category: "math", keywords: "dagger hermitian adjoint", codepoint: "U+2020"),
        GreyboardGlyphItem(symbol: "⊥", name: "Perpendicular / Orthogonal", category: "math", keywords: "perpendicular orthogonal perp", codepoint: "U+22A5"),
        GreyboardGlyphItem(symbol: "∥", name: "Parallel To / Norm", category: "math", keywords: "parallel norm", codepoint: "U+2225"),
        GreyboardGlyphItem(symbol: "∠", name: "Angle", category: "math", keywords: "angle geometry", codepoint: "U+2220"),
        GreyboardGlyphItem(symbol: "Å", name: "Angstrom Sign", category: "math", keywords: "angstrom wavelength unit", codepoint: "U+212B"),

        // Arrows & Logic
        GreyboardGlyphItem(symbol: "→", name: "Rightwards Arrow", category: "arrows", keywords: "right arrow -> to yields", codepoint: "U+2192"),
        GreyboardGlyphItem(symbol: "←", name: "Leftwards Arrow", category: "arrows", keywords: "left arrow <- back", codepoint: "U+2190"),
        GreyboardGlyphItem(symbol: "↑", name: "Upwards Arrow", category: "arrows", keywords: "up arrow", codepoint: "U+2191"),
        GreyboardGlyphItem(symbol: "↓", name: "Downwards Arrow", category: "arrows", keywords: "down arrow", codepoint: "U+2193"),
        GreyboardGlyphItem(symbol: "↔", name: "Left Right Arrow", category: "arrows", keywords: "left right <-> bidirectional", codepoint: "U+2194"),
        GreyboardGlyphItem(symbol: "↕", name: "Up Down Arrow", category: "arrows", keywords: "up down vertical", codepoint: "U+2195"),
        GreyboardGlyphItem(symbol: "↖", name: "North West Arrow", category: "arrows", keywords: "diagonal up left", codepoint: "U+2196"),
        GreyboardGlyphItem(symbol: "↗", name: "North East Arrow", category: "arrows", keywords: "diagonal up right external", codepoint: "U+2197"),
        GreyboardGlyphItem(symbol: "↘", name: "South East Arrow", category: "arrows", keywords: "diagonal down right", codepoint: "U+2198"),
        GreyboardGlyphItem(symbol: "↙", name: "South West Arrow", category: "arrows", keywords: "diagonal down left", codepoint: "U+2199"),
        GreyboardGlyphItem(symbol: "⇒", name: "Rightwards Double Arrow (Implies)", category: "arrows", keywords: "implies double right =>", codepoint: "U+21D2"),
        GreyboardGlyphItem(symbol: "⇐", name: "Leftwards Double Arrow", category: "arrows", keywords: "double left <=", codepoint: "U+21D0"),
        GreyboardGlyphItem(symbol: "⇔", name: "Left Right Double Arrow (Iff)", category: "arrows", keywords: "iff equivalence <=> bidirectional", codepoint: "U+21D4"),
        GreyboardGlyphItem(symbol: "↦", name: "Rightwards Arrow from Bar (Maps To)", category: "arrows", keywords: "maps to function |->", codepoint: "U+21A6"),
        GreyboardGlyphItem(symbol: "↪", name: "Rightwards Arrow with Hook", category: "arrows", keywords: "hook embed injection", codepoint: "U+21AA"),
        GreyboardGlyphItem(symbol: "↩", name: "Leftwards Arrow with Hook", category: "arrows", keywords: "return hook", codepoint: "U+21A9"),
        GreyboardGlyphItem(symbol: "⟶", name: "Long Rightwards Arrow", category: "arrows", keywords: "long right arrow -->", codepoint: "U+27F6"),
        GreyboardGlyphItem(symbol: "⟵", name: "Long Leftwards Arrow", category: "arrows", keywords: "long left arrow <--", codepoint: "U+27F5"),
        GreyboardGlyphItem(symbol: "⟷", name: "Long Left Right Arrow", category: "arrows", keywords: "long bidirectional <-->", codepoint: "U+27F7"),
        GreyboardGlyphItem(symbol: "⟹", name: "Long Rightwards Double Arrow", category: "arrows", keywords: "long implies ==>", codepoint: "U+27F9"),
        GreyboardGlyphItem(symbol: "⟺", name: "Long Left Right Double Arrow", category: "arrows", keywords: "long iff <=>", codepoint: "U+27FA"),
        GreyboardGlyphItem(symbol: "⇄", name: "Rightwards over Leftwards Arrows", category: "arrows", keywords: "equilibrium reversible exchange", codepoint: "U+21C4"),
        GreyboardGlyphItem(symbol: "⇅", name: "Upwards and Downwards Arrows", category: "arrows", keywords: "sort up down", codepoint: "U+21C5"),
        GreyboardGlyphItem(symbol: "↻", name: "Clockwise Open Circle Arrow", category: "arrows", keywords: "refresh reload clockwise", codepoint: "U+21BB"),
        GreyboardGlyphItem(symbol: "↺", name: "Anticlockwise Open Circle Arrow", category: "arrows", keywords: "undo counter clockwise", codepoint: "U+21BA"),
        GreyboardGlyphItem(symbol: "¬", name: "Not Sign", category: "arrows", keywords: "not negation logic", codepoint: "U+00AC"),
        GreyboardGlyphItem(symbol: "∧", name: "Logical And", category: "arrows", keywords: "and wedge logic", codepoint: "U+2227"),
        GreyboardGlyphItem(symbol: "∨", name: "Logical Or", category: "arrows", keywords: "or vee logic", codepoint: "U+2228"),
        GreyboardGlyphItem(symbol: "⊕", name: "Exclusive Or", category: "arrows", keywords: "xor logic", codepoint: "U+2295"),
        GreyboardGlyphItem(symbol: "∴", name: "Therefore", category: "arrows", keywords: "therefore proof", codepoint: "U+2234"),
        GreyboardGlyphItem(symbol: "∵", name: "Because", category: "arrows", keywords: "because since proof", codepoint: "U+2235"),
        GreyboardGlyphItem(symbol: "∎", name: "End of Proof (QED)", category: "arrows", keywords: "qed tombstone proof", codepoint: "U+220E"),

        // Punctuation, Units & Fractions
        GreyboardGlyphItem(symbol: "—", name: "Em Dash", category: "punct", keywords: "em dash -- long dash", codepoint: "U+2014"),
        GreyboardGlyphItem(symbol: "–", name: "En Dash", category: "punct", keywords: "en dash range", codepoint: "U+2013"),
        GreyboardGlyphItem(symbol: "•", name: "Bullet", category: "punct", keywords: "bullet list dot", codepoint: "U+2022"),
        GreyboardGlyphItem(symbol: "‣", name: "Triangular Bullet", category: "punct", keywords: "triangle bullet", codepoint: "U+2023"),
        GreyboardGlyphItem(symbol: "◦", name: "White Bullet", category: "punct", keywords: "white bullet circle", codepoint: "U+25E6"),
        GreyboardGlyphItem(symbol: "…", name: "Horizontal Ellipsis", category: "punct", keywords: "ellipsis dots ...", codepoint: "U+2026"),
        GreyboardGlyphItem(symbol: "°", name: "Degree Sign", category: "punct", keywords: "degree temperature angle deg", codepoint: "U+00B0"),
        GreyboardGlyphItem(symbol: "℃", name: "Degree Celsius", category: "punct", keywords: "celsius temperature c", codepoint: "U+2103"),
        GreyboardGlyphItem(symbol: "℉", name: "Degree Fahrenheit", category: "punct", keywords: "fahrenheit temperature f", codepoint: "U+2109"),
        GreyboardGlyphItem(symbol: "′", name: "Prime (Feet / Arcminutes)", category: "punct", keywords: "prime derivative minute", codepoint: "U+2032"),
        GreyboardGlyphItem(symbol: "″", name: "Double Prime (Inches / Arcseconds)", category: "punct", keywords: "double prime second", codepoint: "U+2033"),
        GreyboardGlyphItem(symbol: "‰", name: "Per Mille Sign", category: "punct", keywords: "permille thousand", codepoint: "U+2030"),
        GreyboardGlyphItem(symbol: "§", name: "Section Sign", category: "punct", keywords: "section law clause", codepoint: "U+00A7"),
        GreyboardGlyphItem(symbol: "¶", name: "Pilcrow / Paragraph Sign", category: "punct", keywords: "pilcrow paragraph", codepoint: "U+00B6"),
        GreyboardGlyphItem(symbol: "※", name: "Reference Mark", category: "punct", keywords: "reference note mark", codepoint: "U+203B"),
        GreyboardGlyphItem(symbol: "№", name: "Numero Sign", category: "punct", keywords: "numero number no", codepoint: "U+2116"),
        GreyboardGlyphItem(symbol: "©", name: "Copyright Sign", category: "punct", keywords: "copyright (c)", codepoint: "U+00A9"),
        GreyboardGlyphItem(symbol: "®", name: "Registered Sign", category: "punct", keywords: "registered trademark (r)", codepoint: "U+00AE"),
        GreyboardGlyphItem(symbol: "™", name: "Trade Mark Sign", category: "punct", keywords: "trademark tm", codepoint: "U+2122"),
        GreyboardGlyphItem(symbol: "«", name: "Left Double Angle Quote", category: "punct", keywords: "guillemet quote left", codepoint: "U+00AB"),
        GreyboardGlyphItem(symbol: "»", name: "Right Double Angle Quote", category: "punct", keywords: "guillemet quote right", codepoint: "U+00BB"),
        GreyboardGlyphItem(symbol: "“", name: "Left Double Quotation Mark", category: "punct", keywords: "curly quote open", codepoint: "U+201C"),
        GreyboardGlyphItem(symbol: "”", name: "Right Double Quotation Mark", category: "punct", keywords: "curly quote close", codepoint: "U+201D"),
        GreyboardGlyphItem(symbol: "‘", name: "Left Single Quotation Mark", category: "punct", keywords: "single quote open", codepoint: "U+2018"),
        GreyboardGlyphItem(symbol: "’", name: "Right Single Quotation Mark", category: "punct", keywords: "single quote apostrophe", codepoint: "U+2019"),
        GreyboardGlyphItem(symbol: "¡", name: "Inverted Exclamation Mark", category: "punct", keywords: "spanish exclamation", codepoint: "U+00A1"),
        GreyboardGlyphItem(symbol: "¿", name: "Inverted Question Mark", category: "punct", keywords: "spanish question", codepoint: "U+00BF"),
        GreyboardGlyphItem(symbol: "½", name: "Vulgar Fraction One Half", category: "punct", keywords: "half 1/2 fraction", codepoint: "U+00BD"),
        GreyboardGlyphItem(symbol: "⅓", name: "Vulgar Fraction One Third", category: "punct", keywords: "third 1/3 fraction", codepoint: "U+2153"),
        GreyboardGlyphItem(symbol: "⅔", name: "Vulgar Fraction Two Thirds", category: "punct", keywords: "two thirds 2/3 fraction", codepoint: "U+2154"),
        GreyboardGlyphItem(symbol: "¼", name: "Vulgar Fraction One Quarter", category: "punct", keywords: "quarter 1/4 fraction", codepoint: "U+00BC"),
        GreyboardGlyphItem(symbol: "¾", name: "Vulgar Fraction Three Quarters", category: "punct", keywords: "three quarters 3/4", codepoint: "U+00BE"),
        GreyboardGlyphItem(symbol: "⅛", name: "Vulgar Fraction One Eighth", category: "punct", keywords: "eighth 1/8 fraction", codepoint: "U+215B"),
        GreyboardGlyphItem(symbol: "⅜", name: "Vulgar Fraction Three Eighths", category: "punct", keywords: "three eighths 3/8", codepoint: "U+215C"),
        GreyboardGlyphItem(symbol: "⅝", name: "Vulgar Fraction Five Eighths", category: "punct", keywords: "five eighths 5/8", codepoint: "U+215D"),
        GreyboardGlyphItem(symbol: "⅞", name: "Vulgar Fraction Seven Eighths", category: "punct", keywords: "seven eighths 7/8", codepoint: "U+215E"),

        // Currency
        GreyboardGlyphItem(symbol: "₹", name: "Indian Rupee Sign", category: "currency", keywords: "rupee inr india currency", codepoint: "U+20B9"),
        GreyboardGlyphItem(symbol: "$", name: "Dollar Sign", category: "currency", keywords: "dollar usd currency", codepoint: "U+0024"),
        GreyboardGlyphItem(symbol: "€", name: "Euro Sign", category: "currency", keywords: "euro eur currency", codepoint: "U+20AC"),
        GreyboardGlyphItem(symbol: "£", name: "Pound Sterling Sign", category: "currency", keywords: "pound gbp currency", codepoint: "U+00A3"),
        GreyboardGlyphItem(symbol: "¥", name: "Yen / Yuan Sign", category: "currency", keywords: "yen yuan jpy cny", codepoint: "U+00A5"),
        GreyboardGlyphItem(symbol: "₩", name: "Won Sign", category: "currency", keywords: "won krw korea", codepoint: "U+20A9"),
        GreyboardGlyphItem(symbol: "₽", name: "Ruble Sign", category: "currency", keywords: "ruble rub russia", codepoint: "U+20BD"),
        GreyboardGlyphItem(symbol: "₺", name: "Turkish Lira Sign", category: "currency", keywords: "lira try turkey", codepoint: "U+20BA"),
        GreyboardGlyphItem(symbol: "฿", name: "Thai Baht Sign", category: "currency", keywords: "baht thb thailand", codepoint: "U+0E3F"),
        GreyboardGlyphItem(symbol: "₫", name: "Dong Sign", category: "currency", keywords: "dong vnd vietnam", codepoint: "U+20AB"),
        GreyboardGlyphItem(symbol: "₪", name: "New Sheqel Sign", category: "currency", keywords: "shekel ils", codepoint: "U+20AA"),
        GreyboardGlyphItem(symbol: "¢", name: "Cent Sign", category: "currency", keywords: "cent coin", codepoint: "U+00A2"),
        GreyboardGlyphItem(symbol: "₿", name: "Bitcoin Sign", category: "currency", keywords: "bitcoin btc crypto", codepoint: "U+20BF"),

        // Latin & Accents
        GreyboardGlyphItem(symbol: "é", name: "Latin Small E with Acute", category: "latin", keywords: "e acute cafe resume", codepoint: "U+00E9"),
        GreyboardGlyphItem(symbol: "è", name: "Latin Small E with Grave", category: "latin", keywords: "e grave", codepoint: "U+00E8"),
        GreyboardGlyphItem(symbol: "ê", name: "Latin Small E with Circumflex", category: "latin", keywords: "e circumflex", codepoint: "U+00EA"),
        GreyboardGlyphItem(symbol: "ë", name: "Latin Small E with Diaeresis", category: "latin", keywords: "e umlaut", codepoint: "U+00EB"),
        GreyboardGlyphItem(symbol: "á", name: "Latin Small A with Acute", category: "latin", keywords: "a acute", codepoint: "U+00E1"),
        GreyboardGlyphItem(symbol: "à", name: "Latin Small A with Grave", category: "latin", keywords: "a grave", codepoint: "U+00E0"),
        GreyboardGlyphItem(symbol: "ä", name: "Latin Small A with Diaeresis", category: "latin", keywords: "a umlaut", codepoint: "U+00E4"),
        GreyboardGlyphItem(symbol: "å", name: "Latin Small A with Ring Above", category: "latin", keywords: "a ring nordic", codepoint: "U+00E5"),
        GreyboardGlyphItem(symbol: "í", name: "Latin Small I with Acute", category: "latin", keywords: "i acute", codepoint: "U+00ED"),
        GreyboardGlyphItem(symbol: "ï", name: "Latin Small I with Diaeresis", category: "latin", keywords: "i umlaut naive", codepoint: "U+00EF"),
        GreyboardGlyphItem(symbol: "ó", name: "Latin Small O with Acute", category: "latin", keywords: "o acute", codepoint: "U+00F3"),
        GreyboardGlyphItem(symbol: "ö", name: "Latin Small O with Diaeresis", category: "latin", keywords: "o umlaut schrodinger", codepoint: "U+00F6"),
        GreyboardGlyphItem(symbol: "ø", name: "Latin Small O with Stroke", category: "latin", keywords: "o slash nordic", codepoint: "U+00F8"),
        GreyboardGlyphItem(symbol: "ú", name: "Latin Small U with Acute", category: "latin", keywords: "u acute", codepoint: "U+00FA"),
        GreyboardGlyphItem(symbol: "ü", name: "Latin Small U with Diaeresis", category: "latin", keywords: "u umlaut", codepoint: "U+00FC"),
        GreyboardGlyphItem(symbol: "ñ", name: "Latin Small N with Tilde", category: "latin", keywords: "n tilde spanish", codepoint: "U+00F1"),
        GreyboardGlyphItem(symbol: "ç", name: "Latin Small C with Cedilla", category: "latin", keywords: "c cedilla facade", codepoint: "U+00E7"),
        GreyboardGlyphItem(symbol: "ß", name: "Latin Small Sharp S (Eszett)", category: "latin", keywords: "sharp s german eszett", codepoint: "U+00DF"),
        GreyboardGlyphItem(symbol: "æ", name: "Latin Small Ligature AE", category: "latin", keywords: "ae ligature", codepoint: "U+00E6"),
        GreyboardGlyphItem(symbol: "œ", name: "Latin Small Ligature OE", category: "latin", keywords: "oe ligature", codepoint: "U+0153"),

        // Mac & Keys ( honored in Steve Jobs' Bondi Blue)
        GreyboardGlyphItem(symbol: "", name: "Apple Logo (Bondi Blue Tribute)", category: "mac", keywords: "apple logo steve jobs bondi blue mac", codepoint: "U+F8FF"),
        GreyboardGlyphItem(symbol: "⌘", name: "Command Key (Place of Interest)", category: "mac", keywords: "command cmd clover apple", codepoint: "U+2318"),
        GreyboardGlyphItem(symbol: "⌥", name: "Option / Alt Key", category: "mac", keywords: "option opt alt modifier", codepoint: "U+2325"),
        GreyboardGlyphItem(symbol: "⇧", name: "Shift Key", category: "mac", keywords: "shift uppercase modifier", codepoint: "U+21E7"),
        GreyboardGlyphItem(symbol: "⌃", name: "Control Key", category: "mac", keywords: "control ctrl caret modifier", codepoint: "U+2303"),
        GreyboardGlyphItem(symbol: "⇪", name: "Caps Lock", category: "mac", keywords: "capslock caps lock", codepoint: "U+21EA"),
        GreyboardGlyphItem(symbol: "⏎", name: "Return Symbol", category: "mac", keywords: "return enter newline", codepoint: "U+23CE"),
        GreyboardGlyphItem(symbol: "⌫", name: "Delete / Backspace Left", category: "mac", keywords: "delete backspace", codepoint: "U+232B"),
        GreyboardGlyphItem(symbol: "⌦", name: "Forward Delete", category: "mac", keywords: "forward delete fn", codepoint: "U+2326"),
        GreyboardGlyphItem(symbol: "⎋", name: "Escape Key", category: "mac", keywords: "escape esc", codepoint: "U+238B"),
        GreyboardGlyphItem(symbol: "⇥", name: "Tab Right", category: "mac", keywords: "tab indent", codepoint: "U+21E5"),
        GreyboardGlyphItem(symbol: "⇤", name: "Backtab Left", category: "mac", keywords: "backtab shift tab", codepoint: "U+21E4"),
        GreyboardGlyphItem(symbol: "␣", name: "Spacebar Symbol", category: "mac", keywords: "space spacebar", codepoint: "U+2423"),
        GreyboardGlyphItem(symbol: "⏏", name: "Eject Symbol", category: "mac", keywords: "eject media", codepoint: "U+23CF"),

        // Super & Sub
        GreyboardGlyphItem(symbol: "⁰", name: "Superscript Zero", category: "scripts", keywords: "super 0 zero exponent", codepoint: "U+2070"),
        GreyboardGlyphItem(symbol: "¹", name: "Superscript One", category: "scripts", keywords: "super 1 one exponent", codepoint: "U+00B9"),
        GreyboardGlyphItem(symbol: "²", name: "Superscript Two (Squared)", category: "scripts", keywords: "super 2 squared exponent", codepoint: "U+00B2"),
        GreyboardGlyphItem(symbol: "³", name: "Superscript Three (Cubed)", category: "scripts", keywords: "super 3 cubed exponent", codepoint: "U+00B3"),
        GreyboardGlyphItem(symbol: "⁴", name: "Superscript Four", category: "scripts", keywords: "super 4 four exponent", codepoint: "U+2074"),
        GreyboardGlyphItem(symbol: "⁵", name: "Superscript Five", category: "scripts", keywords: "super 5 five exponent", codepoint: "U+2075"),
        GreyboardGlyphItem(symbol: "⁶", name: "Superscript Six", category: "scripts", keywords: "super 6 six exponent", codepoint: "U+2076"),
        GreyboardGlyphItem(symbol: "⁷", name: "Superscript Seven", category: "scripts", keywords: "super 7 seven exponent", codepoint: "U+2077"),
        GreyboardGlyphItem(symbol: "⁸", name: "Superscript Eight", category: "scripts", keywords: "super 8 eight exponent", codepoint: "U+2078"),
        GreyboardGlyphItem(symbol: "⁹", name: "Superscript Nine", category: "scripts", keywords: "super 9 nine exponent", codepoint: "U+2079"),
        GreyboardGlyphItem(symbol: "⁺", name: "Superscript Plus", category: "scripts", keywords: "super plus ion +", codepoint: "U+207A"),
        GreyboardGlyphItem(symbol: "⁻", name: "Superscript Minus", category: "scripts", keywords: "super minus inverse -", codepoint: "U+207B"),
        GreyboardGlyphItem(symbol: "ⁿ", name: "Superscript Latin Small N", category: "scripts", keywords: "super n power", codepoint: "U+207F"),
        GreyboardGlyphItem(symbol: "ⁱ", name: "Superscript Latin Small I", category: "scripts", keywords: "super i imaginary", codepoint: "U+2071"),
        GreyboardGlyphItem(symbol: "₀", name: "Subscript Zero", category: "scripts", keywords: "sub 0 zero index", codepoint: "U+2080"),
        GreyboardGlyphItem(symbol: "₁", name: "Subscript One", category: "scripts", keywords: "sub 1 one index", codepoint: "U+2081"),
        GreyboardGlyphItem(symbol: "₂", name: "Subscript Two", category: "scripts", keywords: "sub 2 two index h2o", codepoint: "U+2082"),
        GreyboardGlyphItem(symbol: "₃", name: "Subscript Three", category: "scripts", keywords: "sub 3 three index", codepoint: "U+2083"),
        GreyboardGlyphItem(symbol: "₄", name: "Subscript Four", category: "scripts", keywords: "sub 4 four index", codepoint: "U+2084"),
        GreyboardGlyphItem(symbol: "₊", name: "Subscript Plus", category: "scripts", keywords: "sub plus", codepoint: "U+208A"),
        GreyboardGlyphItem(symbol: "₋", name: "Subscript Minus", category: "scripts", keywords: "sub minus", codepoint: "U+208B"),
        GreyboardGlyphItem(symbol: "ₙ", name: "Subscript Latin Small N", category: "scripts", keywords: "sub n index", codepoint: "U+2099"),
        GreyboardGlyphItem(symbol: "ᵢ", name: "Subscript Latin Small I", category: "scripts", keywords: "sub i index", codepoint: "U+1D62"),
        GreyboardGlyphItem(symbol: "ⱼ", name: "Subscript Latin Small J", category: "scripts", keywords: "sub j index", codepoint: "U+2C7C"),
        GreyboardGlyphItem(symbol: "ₓ", name: "Subscript Latin Small X", category: "scripts", keywords: "sub x index", codepoint: "U+2093"),

        // Marks & Shapes
        GreyboardGlyphItem(symbol: "✓", name: "Check Mark", category: "marks", keywords: "check tick done yes", codepoint: "U+2713"),
        GreyboardGlyphItem(symbol: "✔", name: "Heavy Check Mark", category: "marks", keywords: "heavy check tick bold", codepoint: "U+2714"),
        GreyboardGlyphItem(symbol: "✗", name: "Ballot X", category: "marks", keywords: "cross x no fail", codepoint: "U+2717"),
        GreyboardGlyphItem(symbol: "✘", name: "Heavy Ballot X", category: "marks", keywords: "heavy cross x bold", codepoint: "U+2718"),
        GreyboardGlyphItem(symbol: "☐", name: "Ballot Box", category: "marks", keywords: "checkbox empty box todo", codepoint: "U+2610"),
        GreyboardGlyphItem(symbol: "☑", name: "Ballot Box with Check", category: "marks", keywords: "checkbox checked done", codepoint: "U+2611"),
        GreyboardGlyphItem(symbol: "☒", name: "Ballot Box with X", category: "marks", keywords: "checkbox crossed", codepoint: "U+2612"),
        GreyboardGlyphItem(symbol: "★", name: "Black Star", category: "marks", keywords: "star filled favorite", codepoint: "U+2605"),
        GreyboardGlyphItem(symbol: "☆", name: "White Star", category: "marks", keywords: "star outline", codepoint: "U+2606"),
        GreyboardGlyphItem(symbol: "✦", name: "Black Four Pointed Star", category: "marks", keywords: "sparkle star four", codepoint: "U+2726"),
        GreyboardGlyphItem(symbol: "◆", name: "Black Diamond", category: "marks", keywords: "diamond filled", codepoint: "U+25C6"),
        GreyboardGlyphItem(symbol: "◇", name: "White Diamond", category: "marks", keywords: "diamond outline", codepoint: "U+25C7"),
        GreyboardGlyphItem(symbol: "●", name: "Black Circle", category: "marks", keywords: "circle dot filled", codepoint: "U+25CF"),
        GreyboardGlyphItem(symbol: "○", name: "White Circle", category: "marks", keywords: "circle outline ring", codepoint: "U+25CB"),
        GreyboardGlyphItem(symbol: "■", name: "Black Square", category: "marks", keywords: "square filled box", codepoint: "U+25A0"),
        GreyboardGlyphItem(symbol: "□", name: "White Square", category: "marks", keywords: "square outline checkbox", codepoint: "U+25A1"),
        GreyboardGlyphItem(symbol: "▲", name: "Black Up-Pointing Triangle", category: "marks", keywords: "triangle up", codepoint: "U+25B2"),
        GreyboardGlyphItem(symbol: "▼", name: "Black Down-Pointing Triangle", category: "marks", keywords: "triangle down", codepoint: "U+25BC"),
        GreyboardGlyphItem(symbol: "◀", name: "Black Left-Pointing Triangle", category: "marks", keywords: "triangle left", codepoint: "U+25C0"),
        GreyboardGlyphItem(symbol: "▶", name: "Black Right-Pointing Triangle", category: "marks", keywords: "triangle right play", codepoint: "U+25B6"),
        GreyboardGlyphItem(symbol: "⚠", name: "Warning Sign", category: "marks", keywords: "warning caution alert", codepoint: "U+26A0"),
        GreyboardGlyphItem(symbol: "⚡", name: "High Voltage Sign", category: "marks", keywords: "lightning bolt fast energy", codepoint: "U+26A1"),
        GreyboardGlyphItem(symbol: "⚙", name: "Gear / Settings", category: "marks", keywords: "gear settings cog", codepoint: "U+2699"),
        GreyboardGlyphItem(symbol: "♪", name: "Eighth Note", category: "marks", keywords: "music note", codepoint: "U+266A"),
        GreyboardGlyphItem(symbol: "♫", name: "Beamed Eighth Notes", category: "marks", keywords: "music notes", codepoint: "U+266B"),
        GreyboardGlyphItem(symbol: "♠", name: "Black Spade Suit", category: "marks", keywords: "spade card", codepoint: "U+2660"),
        GreyboardGlyphItem(symbol: "♣", name: "Black Club Suit", category: "marks", keywords: "club card", codepoint: "U+2663"),
        GreyboardGlyphItem(symbol: "♥", name: "Black Heart Suit", category: "marks", keywords: "heart love card", codepoint: "U+2665"),
        GreyboardGlyphItem(symbol: "♦", name: "Black Diamond Suit", category: "marks", keywords: "diamond card", codepoint: "U+2666")
    ]
}

// MARK: - Reliable Universal Insertion (True Single-Click Across All Apps)
final class GreyboardFirstMouseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class GreyboardDirectGlyphInserter {
    private static var savedBurstItems: [[(NSPasteboard.PasteboardType, Data)]]?
    private static var pendingRestoreWorkItem: DispatchWorkItem?

    static func targetApplication(preferredBundleID: String?, fallbackApp: NSRunningApplication?) -> NSRunningApplication? {
        let myPID = ProcessInfo.processInfo.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != myPID {
            return front
        }
        if let fb = fallbackApp, !fb.isTerminated, fb.processIdentifier != myPID {
            return fb
        }
        if let bid = preferredBundleID,
           let match = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first(where: { !$0.isTerminated && $0.processIdentifier != myPID }) {
            return match
        }
        return NSWorkspace.shared.runningApplications.first(where: {
            $0.processIdentifier != myPID && $0.activationPolicy == .regular && !$0.isTerminated
        })
    }

    static func handFocusToTarget(from window: NSWindow?, to targetApp: NSRunningApplication?, completion: @escaping () -> Void) {
        guard let gbWin = window as? GreyboardWindow else {
            completion()
            return
        }
        gbWin.allowKeyFocus = false
        gbWin.becomesKeyOnlyIfNeeded = true
        gbWin.makeFirstResponder(nil)

        let targetPID = targetApp?.processIdentifier
        let alreadyFocused = !gbWin.isKeyWindow &&
            (targetPID == nil || NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID)
        if alreadyFocused {
            completion()
            return
        }

        gbWin.resignKey()
        if let app = targetApp {
            if #available(macOS 14.0, *) {
                NSApp.yieldActivation(to: app)
            }
            app.activate(options: [])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
            completion()
        }
    }

    private static func postCommandV() {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: false) else {
            return
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    static func insert(
        _ symbol: String,
        window: NSWindow?,
        preferredBundleID: String?,
        fallbackApp: NSRunningApplication?,
        suppressWatcher: @escaping (Int) -> Void
    ) -> String? {
        guard let targetApp = targetApplication(preferredBundleID: preferredBundleID, fallbackApp: fallbackApp) else {
            return nil
        }

        let appName = targetApp.localizedName ?? "App"
        let pb = NSPasteboard.general

        pendingRestoreWorkItem?.cancel()
        if savedBurstItems == nil {
            savedBurstItems = (pb.pasteboardItems ?? []).map { item in
                item.types.compactMap { t in
                    guard let d = item.data(forType: t) else { return nil }
                    return (t, d)
                }
            }
        }

        let c1 = pb.clearContents()
        suppressWatcher(c1)
        pb.setString(symbol, forType: .string)
        suppressWatcher(pb.changeCount)

        let scheduleRestore = {
            let restoreItem = DispatchWorkItem {
                let saved = savedBurstItems ?? []
                savedBurstItems = nil
                let c2 = pb.clearContents()
                suppressWatcher(c2)
                if !saved.isEmpty {
                    let restored: [NSPasteboardItem] = saved.map { pairs in
                        let pItem = NSPasteboardItem()
                        for (t, d) in pairs {
                            pItem.setData(d, forType: t)
                        }
                        return pItem
                    }
                    pb.writeObjects(restored)
                    suppressWatcher(pb.changeCount)
                }
            }
            pendingRestoreWorkItem = restoreItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: restoreItem)
        }

        // Instant 0ms path when target app already holds focus
        let gbWin = window as? GreyboardWindow
        let targetIsFront = NSWorkspace.shared.frontmostApplication?.processIdentifier == targetApp.processIdentifier
        if targetIsFront && gbWin?.isKeyWindow != true {
            greyboardDiagLog("DEBUG", "insert path=instant target=\(appName)")
            postCommandV()
            scheduleRestore()
            return appName
        }

        greyboardDiagLog("DEBUG", "insert path=handoff target=\(appName)")
        handFocusToTarget(from: window, to: targetApp) {
            postCommandV()
            scheduleRestore()
        }
        return appName
    }
}

// MARK: - Single-Click Etched Glass Glyph Cell
final class GreyboardEtchedGlyphCell: NSView {
    let item: GreyboardGlyphItem
    let isAppleTribute: Bool
    let isPinned: Bool
    var onPick: ((GreyboardGlyphItem) -> Void)?

    private let glyphLabel = NSTextField(labelWithString: "")
    private let hoverGlow = CALayer()
    private var isHighlighted = false

    private static let bondiBlue = NSColor(calibratedRed: 0.0, green: 0.584, blue: 0.714, alpha: 1.0)
    private static let bondiGlyphTint = NSColor(calibratedRed: 0.42, green: 0.88, blue: 0.99, alpha: 1.0)

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // A click anywhere on the tile belongs to the tile, never to a child
    // label, and must never turn into a drag of the whole window.
    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }

    init(frame: NSRect, item: GreyboardGlyphItem, isPinned: Bool) {
        self.item = item
        self.isAppleTribute = (item.symbol == "")
        self.isPinned = isPinned
        super.init(frame: frame)
        wantsLayer = true

        hoverGlow.frame = bounds.insetBy(dx: 3, dy: 3)
        hoverGlow.cornerRadius = 10
        hoverGlow.cornerCurve = .continuous
        if isAppleTribute {
            hoverGlow.backgroundColor = Self.bondiBlue.withAlphaComponent(0.28).cgColor
            hoverGlow.borderWidth = 1.0
            hoverGlow.borderColor = Self.bondiBlue.withAlphaComponent(0.80).cgColor
        } else {
            hoverGlow.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
            hoverGlow.borderWidth = 0.6
            hoverGlow.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        }
        layer?.addSublayer(hoverGlow)

        if isPinned {
            let pinDot = CALayer()
            pinDot.frame = CGRect(x: bounds.width - 10, y: 6, width: 4, height: 4)
            pinDot.cornerRadius = 2
            pinDot.backgroundColor = (isAppleTribute ? Self.bondiGlyphTint : NSColor.white.withAlphaComponent(0.88)).cgColor
            layer?.addSublayer(pinDot)
        }

        glyphLabel.stringValue = item.symbol
        glyphLabel.alignment = .center
        glyphLabel.font = NSFont.systemFont(ofSize: 20, weight: .regular)
        glyphLabel.textColor = isAppleTribute ? Self.bondiGlyphTint : NSColor.white.withAlphaComponent(0.97)
        glyphLabel.frame = NSRect(x: 0, y: (bounds.height - 25) / 2, width: bounds.width, height: 25)
        addSubview(glyphLabel)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setHighlighted(_ highlighted: Bool) {
        guard isHighlighted != highlighted else { return }
        isHighlighted = highlighted
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if isAppleTribute {
            hoverGlow.backgroundColor = Self.bondiBlue.withAlphaComponent(highlighted ? 0.45 : 0.28).cgColor
            hoverGlow.borderColor = Self.bondiGlyphTint.withAlphaComponent(highlighted ? 0.98 : 0.80).cgColor
        } else {
            hoverGlow.backgroundColor = highlighted ? NSColor.white.withAlphaComponent(0.22).cgColor : NSColor.white.withAlphaComponent(0.06).cgColor
            hoverGlow.borderColor = highlighted ? NSColor.white.withAlphaComponent(0.50).cgColor : NSColor.white.withAlphaComponent(0.10).cgColor
        }
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        greyboardDiagLog("DEBUG", "tile mouseDown symbol=\(item.symbol) keyWindow=\(window?.isKeyWindow ?? false)")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hoverGlow.backgroundColor = isAppleTribute
            ? Self.bondiBlue.withAlphaComponent(0.58).cgColor
            : NSColor.white.withAlphaComponent(0.38).cgColor
        CATransaction.commit()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { [weak self] in
            guard let self = self else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if self.isAppleTribute {
                self.hoverGlow.backgroundColor = Self.bondiBlue.withAlphaComponent(self.isHighlighted ? 0.45 : 0.28).cgColor
            } else {
                self.hoverGlow.backgroundColor = self.isHighlighted ? NSColor.white.withAlphaComponent(0.22).cgColor : NSColor.white.withAlphaComponent(0.06).cgColor
            }
            CATransaction.commit()
        }
        onPick?(item)
    }
}

final class GreyboardTypecaseMatrixView: NSView {
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    var onHoverItem: ((GreyboardGlyphItem?) -> Void)?
    var onTogglePin: ((GreyboardGlyphItem) -> Void)?
    private weak var activeHoveredCell: GreyboardEtchedGlyphCell?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    func clearHover() {
        activeHoveredCell?.setHighlighted(false)
        activeHoveredCell = nil
        onHoverItem?(nil)
    }

    private func cell(at windowPoint: NSPoint) -> GreyboardEtchedGlyphCell? {
        let pt = convert(windowPoint, from: nil)
        for sub in subviews {
            if let cell = sub as? GreyboardEtchedGlyphCell, cell.frame.contains(pt) {
                return cell
            }
        }
        return nil
    }

    override func mouseMoved(with event: NSEvent) {
        let found = cell(at: event.locationInWindow)
        if found !== activeHoveredCell {
            activeHoveredCell?.setHighlighted(false)
            activeHoveredCell = found
            found?.setHighlighted(true)
            onHoverItem?(found?.item)
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHover()
    }

    override func rightMouseDown(with event: NSEvent) {
        if let target = cell(at: event.locationInWindow) {
            onTogglePin?(target.item)
        }
    }
}

// MARK: - Clean Rounded Symbol Container (Dark Only Inside Its Border)
final class GreyboardCurvedSymbolContainerView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.04, alpha: 0.80).cgColor
        layer?.borderWidth = 0.85
        layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Greyboard Frost / Crystal Title Plaque
@_silgen_name("CGSDefaultConnectionForThread")
private func greyboardModCGSDefaultConnection() -> UInt32

@_silgen_name("CGSSetWindowBackgroundBlurRadius")
@discardableResult
private func greyboardModCGSSetBlurRadius(_ connection: UInt32, _ windowNumber: Int, _ radius: Int) -> Int32

private func greyboardLockFrostBlur(_ window: NSWindow?, radius: Int) {
    guard let window else { return }
    let conn = greyboardModCGSDefaultConnection()
    guard conn != 0 else { return }
    greyboardModCGSSetBlurRadius(conn, window.windowNumber, radius)
}

private struct GreyboardOilUniforms {
    var time: Float
    var hover: Float
    var cursorX: Float
    var cursorY: Float
    var velX: Float
    var velY: Float
    var tiltX: Float
    var tiltY: Float
    var aspect: Float
    var pad0: Float
    var pad1: Float
    var pad2: Float
    var trail0: SIMD4<Float>
    var trail1: SIMD4<Float>
    var trail2: SIMD4<Float>
    var trail3: SIMD4<Float>
}

private let greyboardOilMetalSource = """
#include <metal_stdlib>
using namespace metal;

struct OilUniforms {
    float time;
    float hover;
    float cursorX;
    float cursorY;
    float velX;
    float velY;
    float tiltX;
    float tiltY;
    float aspect;
    float pad0;
    float pad1;
    float pad2;
    float4 trail0;
    float4 trail1;
    float4 trail2;
    float4 trail3;
};

struct VSOut {
    float4 position [[position]];
    float2 uv;
};

vertex VSOut gbOilVertex(uint vid [[vertex_id]]) {
    float2 pos[4] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2( 1.0,  1.0)
    };
    float2 uv[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };
    VSOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = uv[vid];
    return out;
}

float gbHash(float2 p) {
    p = fract(p * float2(127.1, 311.7));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

float gbNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = gbHash(i);
    float b = gbHash(i + float2(1.0, 0.0));
    float c = gbHash(i + float2(0.0, 1.0));
    float d = gbHash(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float gbFbm(float2 p) {
    float v = 0.0;
    float amp = 0.5;
    float2x2 rot = float2x2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        v += amp * gbNoise(p);
        p = rot * p * 2.02 + float2(13.7, 29.3);
        amp *= 0.5;
    }
    return v;
}

// Luminous thin-film interference (HTML lab optical phase model, zero-blue pearl/silver/rose/champagne)
float3 gbThinFilmLuminescence(float opd) {
    float3 phase = opd * float3(6.2831853, 6.62, 6.45) + float3(0.10, 0.58, 0.42);
    float3 wave = 0.5 + 0.5 * cos(phase);

    // Sculpt luminous pearlescent ribbons without dark muddy valleys
    float3 pearlBase = float3(0.84, 0.85, 0.87);
    float3 tint = float3(
        0.86 + 0.14 * wave.r,
        0.83 + 0.15 * wave.g,
        0.80 + 0.13 * wave.b
    );
    // Keep strictly zero-blue: blue channel never dominates red/green
    tint.b = min(tint.b, max(tint.r, tint.g) * 0.94);

    float crest = pow(max(wave.r, wave.g), 2.2);
    return mix(pearlBase, tint, 0.85) + float3(0.14, 0.13, 0.11) * crest;
}

fragment float4 gbOilFragment(VSOut in [[stage_in]], constant OilUniforms& u [[buffer(0)]]) {
    float2 uv = in.uv;
    float2 p = float2((uv.x - 0.5) * u.aspect, uv.y - 0.5);
    float2 cur = float2((u.cursorX - 0.5) * u.aspect, u.cursorY - 0.5);

    // Compact refractive distortion lens + shear wake around cursor (no large circular blob)
    float2 dCur = p - cur;
    float dist = length(dCur);
    float lens = exp(-dist * dist * 56.0) * u.hover;
    float2 refractPull = -dCur * (lens * 0.72);
    float2 swirlShear = float2(-dCur.y, dCur.x) * (lens * 0.95);
    float2 dragFlow = float2(u.velX, u.velY) * (lens * 0.38);

    float4 trails[4] = { u.trail0, u.trail1, u.trail2, u.trail3 };
    float2 trailWarp = float2(0.0);
    float trailPhase = 0.0;
    for (int i = 0; i < 4; i++) {
        float2 tp = float2((trails[i].x - 0.5) * u.aspect, trails[i].y - 0.5);
        float age = trails[i].z;
        float strength = trails[i].w;
        if (strength > 0.001) {
            float2 diff = p - tp;
            float td = length(diff);
            float env = exp(-td * td * 34.0) * exp(-age * 2.6) * strength;
            float2 perp = float2(-diff.y, diff.x);
            trailWarp += (perp * 0.45 - diff * 0.30) * env;
            trailPhase += env * 1.35;
        }
    }

    float2 distortion = refractPull + swirlShear + dragFlow + trailWarp;
    float t = u.time * 0.18;

    // Smooth optical film thickness field
    float2 q = p * 1.75 + distortion;
    float f1 = gbFbm(q + float2(t, -t * 0.65));
    float f2 = gbFbm(q * 1.55 + float2(f1 * 1.45 - t * 0.45, f1 * 1.25 + t * 0.35));

    // 3D tilt angle shifts optical path difference across the film
    float tiltOpd = dot(p, float2(u.tiltY, -u.tiltX)) * 4.6;
    float opd = f2 * 2.85 + f1 * 1.15 + tiltOpd + lens * 0.85 + trailPhase;

    float3 filmColor = gbThinFilmLuminescence(opd);

    // Luminous interference contour sheen + crisp glass edge Fresnel
    float fringe = 0.5 + 0.5 * cos(opd * 6.2831853);
    float contourGlow = pow(fringe, 3.0);
    float topFresnel = smoothstep(0.58, 1.0, uv.y) * 0.11;

    float alpha = clamp(
        0.13 + contourGlow * (0.16 + 0.14 * u.hover) + lens * 0.12 + topFresnel,
        0.12,
        0.44
    );
    float3 finalRGB = clamp(filmColor + float3(contourGlow * 0.16), 0.0, 1.0);

    return float4(finalRGB * alpha, alpha);
}
"""

final class GreyboardCrystalPlaqueView: NSView {
    var onReturnToBoard: (() -> Void)?
    weak var linkedLatchView: NSView?

    private let frostTintLayer = CAGradientLayer()
    private var oilMetalLayer: CAMetalLayer?
    private var metalDevice: MTLDevice?
    private var metalQueue: MTLCommandQueue?
    private var metalPipeline: MTLRenderPipelineState?
    private var animTimer: DispatchSourceTimer?
    private var trackingArea: NSTrackingArea?

    private let startTime = CACurrentMediaTime()
    private var isHovered = false
    private var hoverAmount: Float = 0.0
    private var targetCursor = CGPoint(x: 0.5, y: 0.5)
    private var smoothCursor = CGPoint(x: 0.5, y: 0.5)
    private var cursorVelocity = CGPoint.zero
    private var targetTilt = CGPoint.zero
    private var currentTilt = CGPoint.zero
    private var trailPoints: [(x: Float, y: Float, birth: CFTimeInterval, strength: Float)] = []
    private var lastTrailSpawn: CFTimeInterval = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor

        // Subtle pure-frost ice sheen (no dark/black backing board)
        frostTintLayer.frame = bounds
        frostTintLayer.colors = [
            NSColor(calibratedWhite: 1.0, alpha: 0.14).cgColor,
            NSColor(calibratedWhite: 0.96, alpha: 0.05).cgColor,
            NSColor(calibratedWhite: 1.0, alpha: 0.09).cgColor
        ]
        frostTintLayer.startPoint = CGPoint(x: 0.15, y: 1.0)
        frostTintLayer.endPoint = CGPoint(x: 0.85, y: 0.0)
        layer?.addSublayer(frostTintLayer)

        layer?.borderWidth = 0.0
        layer?.borderColor = NSColor.clear.cgColor

        let isCrystal = GreyboardVersion.isCrystalGeneration
        let editionWord = GreyboardVersion.editionName

        let targetGreyboardW = frameRect.width * 0.56
        var mainSize: CGFloat = 33
        while mainSize < 48 {
            let probe = NSAttributedString(string: "Greyboard", attributes: [
                .font: NSFont.systemFont(ofSize: mainSize, weight: .bold),
                .kern: -0.7
            ])
            if probe.size().width >= targetGreyboardW { break }
            mainSize += 1
        }
        while mainSize > 28 {
            let probe = NSAttributedString(string: "Greyboard", attributes: [
                .font: NSFont.systemFont(ofSize: mainSize, weight: .bold),
                .kern: -0.7
            ])
            if probe.size().width <= targetGreyboardW { break }
            mainSize -= 1
        }

        let editionSize = max(17, round(mainSize * 0.48))
        let curvedEditionFont = NSFont(name: "SavoyeLetPlain", size: editionSize + 7)
            ?? NSFont(name: "SnellRoundhand", size: editionSize)
            ?? NSFont(name: "Apple-Chancery", size: editionSize)
            ?? NSFontManager.shared.convert(NSFont.systemFont(ofSize: editionSize, weight: .light), toHaveTrait: .italicFontMask)

        let textShadow = NSShadow()
        textShadow.shadowColor = NSColor.black.withAlphaComponent(0.76)
        textShadow.shadowBlurRadius = 7
        textShadow.shadowOffset = NSSize(width: 0, height: -1.5)

        let editionColor = isCrystal
            ? NSColor.white
            : NSColor(calibratedWhite: 0.96, alpha: 1.0)

        let titleAttr = NSMutableAttributedString(
            string: "Greyboard",
            attributes: [
                .font: NSFont.systemFont(ofSize: mainSize, weight: .bold),
                .foregroundColor: NSColor.white,
                .kern: -0.7,
                .shadow: textShadow
            ]
        )
        titleAttr.append(NSAttributedString(
            string: " ",
            attributes: [
                .font: NSFont.systemFont(ofSize: mainSize, weight: .bold),
                .kern: -2.2
            ]
        ))
        titleAttr.append(NSAttributedString(
            string: editionWord,
            attributes: [
                .font: curvedEditionFont,
                .foregroundColor: editionColor,
                .kern: 0.4,
                .shadow: textShadow
            ]
        ))

        let titleLabel = NSTextField(labelWithAttributedString: titleAttr)
        titleLabel.alignment = .left
        titleLabel.lineBreakMode = .byClipping
        let titleH = max(40, mainSize + 6)
        titleLabel.frame = NSRect(x: 20, y: frameRect.height - 40 - titleH, width: frameRect.width - 32, height: titleH)
        addSubview(titleLabel)

        let versionShadow = NSShadow()
        versionShadow.shadowColor = NSColor.black.withAlphaComponent(0.80)
        versionShadow.shadowBlurRadius = 5
        versionShadow.shadowOffset = NSSize(width: 0, height: -1)
        let verAttr = NSAttributedString(
            string: GreyboardVersion.current,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 13.0, weight: .bold),
                .foregroundColor: NSColor.white,
                .shadow: versionShadow
            ]
        )
        let versionLabel = NSTextField(labelWithAttributedString: verAttr)
        versionLabel.alignment = .left
        versionLabel.frame = NSRect(x: 22, y: titleLabel.frame.minY - 14, width: 160, height: 18)
        addSubview(versionLabel)

        let creditShadow = NSShadow()
        creditShadow.shadowColor = NSColor.black.withAlphaComponent(0.78)
        creditShadow.shadowBlurRadius = 4
        creditShadow.shadowOffset = NSSize(width: 0, height: -1)

        let byFont = NSFontManager.shared.convert(
            NSFont.systemFont(ofSize: 10.5, weight: .regular),
            toHaveTrait: .italicFontMask
        )
        let creditAttr = NSMutableAttributedString(
            string: "by BillyBAt",
            attributes: [
                .font: byFont,
                .foregroundColor: NSColor.white.withAlphaComponent(0.97),
                .kern: 0.3,
                .shadow: creditShadow
            ]
        )
        creditAttr.append(NSAttributedString(
            string: " · ",
            attributes: [
                .font: NSFont.systemFont(ofSize: 10.0, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.75),
                .shadow: creditShadow
            ]
        ))
        creditAttr.append(NSAttributedString(
            string: "HYD",
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.92),
                .kern: 0.6,
                .shadow: creditShadow
            ]
        ))
        let creditLabel = NSTextField(labelWithAttributedString: creditAttr)
        creditLabel.alignment = .right
        let creditSize = creditAttr.size()
        let creditW = ceil(creditSize.width) + 4
        let creditH = ceil(creditSize.height) + 2
        creditLabel.frame = NSRect(
            x: frameRect.width - 15 - creditW,
            y: 10,
            width: creditW,
            height: creditH
        )
        addSubview(creditLabel)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupOilMetalLayer() {
        guard oilMetalLayer == nil,
              let dev = MTLCreateSystemDefaultDevice(),
              let queue = dev.makeCommandQueue(),
              let lib = try? dev.makeLibrary(source: greyboardOilMetalSource, options: nil),
              let vs = lib.makeFunction(name: "gbOilVertex"),
              let fs = lib.makeFunction(name: "gbOilFragment") else {
            return
        }

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vs
        desc.fragmentFunction = fs
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        desc.colorAttachments[0].isBlendingEnabled = true
        desc.colorAttachments[0].rgbBlendOperation = .add
        desc.colorAttachments[0].alphaBlendOperation = .add
        desc.colorAttachments[0].sourceRGBBlendFactor = .one
        desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        desc.colorAttachments[0].sourceAlphaBlendFactor = .one
        desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        guard let pipeline = try? dev.makeRenderPipelineState(descriptor: desc) else {
            return
        }

        let ml = CAMetalLayer()
        ml.device = dev
        ml.pixelFormat = .bgra8Unorm
        ml.isOpaque = false
        ml.framebufferOnly = true
        ml.frame = bounds
        ml.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        layer?.addSublayer(ml)

        self.metalDevice = dev
        self.metalQueue = queue
        self.metalPipeline = pipeline
        self.oilMetalLayer = ml
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        ml.contentsScale = scale
        ml.drawableSize = CGSize(
            width: max(2.0, bounds.width * scale),
            height: max(2.0, bounds.height * scale)
        )
    }

    private func teardownOilMetalLayer() {
        oilMetalLayer?.removeFromSuperlayer()
        oilMetalLayer = nil
        metalPipeline = nil
        metalQueue = nil
        metalDevice = nil
    }

    override func layout() {
        super.layout()
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frostTintLayer.frame = bounds
        if let ml = oilMetalLayer {
            ml.frame = bounds
            ml.contentsScale = scale
            ml.drawableSize = CGSize(
                width: max(2.0, bounds.width * scale),
                height: max(2.0, bounds.height * scale)
            )
        }
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            window?.acceptsMouseMovedEvents = true
            setupOilMetalLayer()
            startOilLoop()
        } else {
            stopOilLoop()
            teardownOilMetalLayer()
            resetTiltImmediate()
        }
    }

    private func startOilLoop() {
        guard animTimer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now(), repeating: .milliseconds(16), leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in
            self?.tickOilAndTilt()
        }
        animTimer = t
        t.resume()
    }

    private func stopOilLoop() {
        animTimer?.cancel()
        animTimer = nil
    }

    private func resetTiltImmediate() {
        isHovered = false
        hoverAmount = 0
        targetTilt = .zero
        currentTilt = .zero
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.transform = CATransform3DIdentity
        linkedLatchView?.layer?.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func tickOilAndTilt() {
        guard superview != nil, let win = window, win.isVisible else { return }

        let now = CACurrentMediaTime()
        let targetHover: Float = isHovered ? 1.0 : 0.0
        hoverAmount += (targetHover - hoverAmount) * 0.14

        let prevX = smoothCursor.x
        let prevY = smoothCursor.y
        smoothCursor.x += (targetCursor.x - smoothCursor.x) * 0.22
        smoothCursor.y += (targetCursor.y - smoothCursor.y) * 0.22

        let vx = Float(smoothCursor.x - prevX) * 14.0
        let vy = Float(smoothCursor.y - prevY) * 14.0
        cursorVelocity.x = cursorVelocity.x * 0.80 + CGFloat(vx) * 0.20
        cursorVelocity.y = cursorVelocity.y * 0.80 + CGFloat(vy) * 0.20

        // Smooth 3D perspective tilt around plaque center (coupled with top latch)
        let goalTilt = isHovered ? targetTilt : .zero
        currentTilt.x += (goalTilt.x - currentTilt.x) * 0.16
        currentTilt.y += (goalTilt.y - currentTilt.y) * 0.16

        if abs(currentTilt.x) > 0.0005 || abs(currentTilt.y) > 0.0005 || isHovered {
            var transform = CATransform3DIdentity
            transform.m34 = -1.0 / 640.0
            transform = CATransform3DRotate(transform, currentTilt.x, 1, 0, 0)
            transform = CATransform3DRotate(transform, currentTilt.y, 0, 1, 0)
            let lift: CGFloat = 1.0 + 0.016 * CGFloat(hoverAmount)
            transform = CATransform3DScale(transform, lift, lift, 1.0)

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let l = layer {
                if l.anchorPoint != CGPoint(x: 0.5, y: 0.5) {
                    let oldFrame = l.frame
                    l.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                    l.frame = oldFrame
                }
                l.transform = transform
            }
            if let latchLayer = linkedLatchView?.layer {
                if latchLayer.anchorPoint != CGPoint(x: 0.5, y: 0.5) {
                    let oldLatchFrame = latchLayer.frame
                    latchLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                    latchLayer.frame = oldLatchFrame
                }
                latchLayer.transform = transform
            }
            CATransaction.commit()
        }

        // Expire old fluid ripples
        trailPoints.removeAll { (now - $0.birth) > 1.35 }

        guard let ml = oilMetalLayer,
              let queue = metalQueue,
              let pipeline = metalPipeline,
              ml.drawableSize.width >= 2,
              ml.drawableSize.height >= 2,
              let drawable = ml.nextDrawable() else {
            return
        }

        func packTrail(_ idx: Int) -> SIMD4<Float> {
            guard idx < trailPoints.count else { return SIMD4<Float>(0, 0, 10, 0) }
            let item = trailPoints[trailPoints.count - 1 - idx]
            return SIMD4<Float>(item.x, item.y, Float(now - item.birth), item.strength)
        }

        var uniforms = GreyboardOilUniforms(
            time: Float(now - startTime),
            hover: hoverAmount,
            cursorX: Float(smoothCursor.x),
            cursorY: Float(smoothCursor.y),
            velX: Float(cursorVelocity.x),
            velY: Float(cursorVelocity.y),
            tiltX: Float(currentTilt.x),
            tiltY: Float(currentTilt.y),
            aspect: Float(max(0.2, bounds.width / max(1.0, bounds.height))),
            pad0: 0,
            pad1: 0,
            pad2: 0,
            trail0: packTrail(0),
            trail1: packTrail(1),
            trail2: packTrail(2),
            trail3: packTrail(3)
        )

        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = drawable.texture
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].storeAction = .store
        rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let cmdBuf = queue.makeCommandBuffer(),
              let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rpd) else {
            return
        }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentBytes(&uniforms, length: MemoryLayout<GreyboardOilUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
        cmdBuf.present(drawable)
        cmdBuf.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    private func updatePointerState(with event: NSEvent, spawnRipple: Bool) {
        let pt = convert(event.locationInWindow, from: nil)
        let w = max(1.0, bounds.width)
        let h = max(1.0, bounds.height)
        let nx = min(1.0, max(0.0, pt.x / w))
        let ny = min(1.0, max(0.0, pt.y / h))

        let dx = nx - targetCursor.x
        let dy = ny - targetCursor.y
        let speed = hypot(dx, dy)
        targetCursor = CGPoint(x: nx, y: ny)

        // Tilt toward pointer (top edge tilts toward user when hovered near top, etc.)
        let normX = (nx - 0.5) * 2.0
        let normY = (ny - 0.5) * 2.0
        let maxPitch: CGFloat = 7.5 * .pi / 180.0
        let maxYaw: CGFloat = 9.5 * .pi / 180.0
        targetTilt = CGPoint(x: -normY * maxPitch, y: normX * maxYaw)

        let now = CACurrentMediaTime()
        if spawnRipple && speed > 0.004 && (now - lastTrailSpawn) > 0.035 {
            lastTrailSpawn = now
            let strength = Float(min(1.35, max(0.35, speed * 18.0)))
            trailPoints.append((x: Float(nx), y: Float(ny), birth: now, strength: strength))
            if trailPoints.count > 12 {
                trailPoints.removeFirst(trailPoints.count - 12)
            }
        }
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updatePointerState(with: event, spawnRipple: true)
        smoothCursor = targetCursor
        trailPoints.append((x: Float(targetCursor.x), y: Float(targetCursor.y), birth: CACurrentMediaTime(), strength: 1.15))

        greyboardLockFrostBlur(window, radius: 52)
    }

    override func mouseMoved(with event: NSEvent) {
        if !isHovered { isHovered = true }
        updatePointerState(with: event, spawnRipple: true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        targetTilt = .zero
        greyboardLockFrostBlur(window, radius: 42)
    }

    override func rightMouseDown(with event: NSEvent) {
        onReturnToBoard?()
    }

    override func mouseDown(with event: NSEvent) {
        updatePointerState(with: event, spawnRipple: true)
        trailPoints.append((x: Float(targetCursor.x), y: Float(targetCursor.y), birth: CACurrentMediaTime(), strength: 1.45))
        if event.modifierFlags.contains(.control) {
            onReturnToBoard?()
        }
    }
}

// MARK: - Latch Secondary Click Gesture Recognizer (Preserves Left-Drag)
final class GreyboardLatchSecondaryTriggerView: NSView {
    var onSecondaryClick: (() -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point),
              let ev = NSApp.currentEvent,
              (ev.type == .rightMouseDown || (ev.type == .leftMouseDown && ev.modifierFlags.contains(.control))) else {
            return nil
        }
        return self
    }

    override func rightMouseDown(with event: NSEvent) {
        onSecondaryClick?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            onSecondaryClick?()
        }
    }
}

// MARK: - Persistent Stats & UI Controller
final class GreyboardTypecaseManager: NSObject {
    struct PersistedStats: Codable {
        var pinned: [String]
        var counts: [String: Int]
        var recent: [String]
    }

    private let statsURL: URL
    private var pinnedSymbols: [String] = []
    private var usageCounts: [String: Int] = [:]
    private var recentOrder: [String] = []

    private weak var surfaceHost: NSView?
    private weak var topLatchRef: NSView?
    private weak var stayBtn: NSButton?
    private weak var searchFieldRef: NSSearchField?
    private weak var clipboardScrollView: NSScrollView?
    private weak var recentBtn: NSButton?
    private weak var pinnedBtn: NSButton?
    private weak var clearBtn: NSButton?
    private weak var pasteAllBtn: NSButton?
    private weak var captureLensBtn: NSButton?

    private var recentBarHost: NSView!
    private var symbolToggleBtn: GreyboardFirstMouseButton!
    private var typecaseContainer: GreyboardCurvedSymbolContainerView!
    private var categoryButtons: [String: NSButton] = [:]
    private var categorySectionY: [String: CGFloat] = [:]
    private var typecaseScrollView: NSScrollView!
    private var typecaseMatrixView: GreyboardTypecaseMatrixView!
    private var inspectorLabel: NSTextField!

    private var crystalPlaqueView: GreyboardCrystalPlaqueView!
    private var lastExternalApp: NSRunningApplication?
    private var pendingGridRefresh: DispatchWorkItem?
    private var plaqueAnimTimer: DispatchSourceTimer?

    private(set) var isTypecaseOpen = false
    private(set) var isPlaqueOpen = false
    private var fullBoardWidth: CGFloat = 380
    private var fullBoardHeight: CGFloat = 500
    private let plaqueWidthTrim: CGFloat = 60
    private let plaqueHeight: CGFloat = 138
    private let plaqueTiltPad: CGFloat = 0

    var getPreferredTargetBundleID: (() -> String?)?
    var suppressWatcherChangeCount: ((Int) -> Void)?
    var keepBoardFloating: (() -> Void)?
    var getWindow: (() -> NSWindow?)?
    var getSearchQuery: (() -> String)?
    var clearSearchQuery: (() -> Void)?

    init(storageFolder: URL) {
        self.statsURL = storageFolder.appendingPathComponent("typecase-stats-v1.json")
        super.init()
        loadStats()

        let myPID = ProcessInfo.processInfo.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != myPID {
            lastExternalApp = front
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.processIdentifier != myPID {
                self.lastExternalApp = app
            }
        }
    }

    private func loadStats() {
        guard let data = try? Data(contentsOf: statsURL),
              let decoded = try? JSONDecoder().decode(PersistedStats.self, from: data) else {
            return
        }
        pinnedSymbols = decoded.pinned
        usageCounts = decoded.counts
        recentOrder = decoded.recent
    }

    private func saveStatsAsync() {
        let payload = PersistedStats(pinned: pinnedSymbols, counts: usageCounts, recent: recentOrder)
        let url = statsURL
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(payload) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func attach(
        to surfaceHost: NSView,
        topLatch: NSView,
        stayBtn: NSButton,
        searchField: NSSearchField,
        recentBtn: NSButton,
        pinnedBtn: NSButton,
        clearBtn: NSButton,
        pasteAllBtn: NSButton,
        clipboardScrollView: NSScrollView,
        captureLensBtn: NSButton? = nil
    ) {
        self.surfaceHost = surfaceHost
        self.topLatchRef = topLatch
        self.stayBtn = stayBtn
        self.searchFieldRef = searchField
        self.recentBtn = recentBtn
        self.pinnedBtn = pinnedBtn
        self.clearBtn = clearBtn
        self.pasteAllBtn = pasteAllBtn
        self.clipboardScrollView = clipboardScrollView
        self.captureLensBtn = captureLensBtn

        let width = surfaceHost.bounds.width
        let height = surfaceHost.bounds.height
        self.fullBoardWidth = width
        self.fullBoardHeight = height

        let trigger = GreyboardLatchSecondaryTriggerView(frame: topLatch.bounds)
        trigger.autoresizingMask = [.width, .height]
        trigger.onSecondaryClick = { [weak self] in
            self?.toggleCrystalPlaque()
        }
        topLatch.addSubview(trigger)

        let clearFrame = clearBtn.frame
        let barY = clearFrame.minY - 26

        symbolToggleBtn = GreyboardFirstMouseButton(title: "", target: self, action: #selector(toggleTypecase))
        symbolToggleBtn.isBordered = false
        symbolToggleBtn.wantsLayer = true
        symbolToggleBtn.layer?.backgroundColor = NSColor.clear.cgColor
        if let chevImg = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Open Symbols") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
            symbolToggleBtn.image = chevImg.withSymbolConfiguration(cfg) ?? chevImg
            symbolToggleBtn.imagePosition = .imageOnly
            symbolToggleBtn.imageScaling = .scaleProportionallyDown
        } else {
            symbolToggleBtn.title = "v"
            symbolToggleBtn.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        }
        symbolToggleBtn.contentTintColor = GreyboardTheme.active.pillTintColor
        symbolToggleBtn.toolTip = "Open Symbols"
        symbolToggleBtn.frame = NSRect(x: clearFrame.maxX - 24, y: barY + 2, width: 24, height: 22)
        surfaceHost.addSubview(symbolToggleBtn)

        recentBarHost = NSView(frame: NSRect(x: 14, y: barY + 2, width: max(40, clearFrame.maxX - 42), height: 22))
        surfaceHost.addSubview(recentBarHost)

        clipboardScrollView.frame = NSRect(x: 8, y: 8, width: width - 16, height: barY - 4)

        buildTypecaseContainer(width: width, height: height)

        let initialPlaqueWidth = max(240, width - plaqueWidthTrim)
        crystalPlaqueView = GreyboardCrystalPlaqueView(frame: NSRect(x: 0, y: 0, width: initialPlaqueWidth, height: plaqueHeight))
        crystalPlaqueView.linkedLatchView = topLatch
        crystalPlaqueView.onReturnToBoard = { [weak self] in
            self?.toggleCrystalPlaque()
        }

        refreshRecentBar()
    }

    func prepareFocusForClick(atWindowPoint pt: NSPoint) {
        guard isTypecaseOpen, let gbWin = getWindow?() as? GreyboardWindow else { return }
        if let sf = searchFieldRef {
            let sfRect = sf.convert(sf.bounds, to: nil)
            if sfRect.contains(pt) {
                gbWin.allowKeyFocus = true
                gbWin.becomesKeyOnlyIfNeeded = false
                return
            }
        }
        gbWin.allowKeyFocus = false
        gbWin.becomesKeyOnlyIfNeeded = true
    }

    private func refreshRecentBar() {
        guard let host = recentBarHost else { return }
        host.subviews.forEach { $0.removeFromSuperview() }
        let items = Array(computePinnedAndRecentItems().prefix(8))
        guard !items.isEmpty else { return }

        let maxSlotW: CGFloat = 30
        let slotW = min(maxSlotW, floor(host.bounds.width / CGFloat(max(items.count, 1))))
        for (idx, item) in items.enumerated() {
            let isApple = (item.symbol == "")
            let btn = GreyboardFirstMouseButton(title: item.symbol, target: self, action: #selector(recentBarGlyphClicked(_:)))
            btn.isBordered = false
            btn.wantsLayer = true
            btn.font = NSFont.systemFont(ofSize: 14.5, weight: .regular)
            btn.contentTintColor = isApple
                ? NSColor(calibratedRed: 0.42, green: 0.88, blue: 0.99, alpha: 1.0)
                : NSColor.white.withAlphaComponent(0.95)
            btn.frame = NSRect(x: CGFloat(idx) * slotW, y: 0, width: slotW - 2, height: 22)
            btn.layer?.cornerRadius = 6
            btn.layer?.backgroundColor = (
                isApple
                ? NSColor(calibratedRed: 0.0, green: 0.584, blue: 0.714, alpha: 0.22)
                : NSColor.white.withAlphaComponent(0.08)
            ).cgColor
            host.addSubview(btn)
        }
    }

    @objc private func recentBarGlyphClicked(_ sender: NSButton) {
        let sym = sender.title
        if let item = GreyboardTypecaseCatalog.all.first(where: { $0.symbol == sym }) {
            pickGlyph(item)
        }
    }

    private func styleGlassButton(_ button: NSButton, active: Bool) {
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 7
        button.layer?.cornerCurve = .continuous
        button.layer?.borderWidth = 0.75
        button.layer?.backgroundColor = (
            active
            ? (GreyboardTheme.active.pillBackgroundColor.blended(withFraction: 0.18, of: .white) ?? GreyboardTheme.active.pillBackgroundColor)
            : GreyboardTheme.active.pillBackgroundColor
        ).cgColor
        button.layer?.borderColor = (
            active
            ? GreyboardTheme.active.tilePinnedBorderColor
            : GreyboardTheme.active.pillBorderColor
        ).cgColor
        button.layer?.cornerRadius = GreyboardTheme.active.controlRadius
        button.layer?.cornerCurve = .continuous
        button.layer?.borderWidth = active ? max(GreyboardTheme.active.pillBorderWidth, 0.9) : GreyboardTheme.active.pillBorderWidth
        button.layer?.shadowColor = NSColor.black.cgColor
        button.layer?.shadowOpacity = GreyboardTheme.active.tileShadowOpacity
        button.layer?.shadowRadius = GreyboardTheme.active.tileShadowRadius * 0.6
        button.layer?.shadowOffset = CGSize(width: 0, height: -1)
        button.contentTintColor = GreyboardTheme.active.pillTintColor
        GreyboardTheme.applyGlassPillSheen(to: button)
    }

    private func buildTypecaseContainer(width: CGFloat, height: CGFloat) {
        typecaseContainer = GreyboardCurvedSymbolContainerView(frame: NSRect(x: 12, y: 10, width: width - 24, height: height - 84))

        let bodyW = typecaseContainer.bounds.width
        let bodyH = typecaseContainer.bounds.height

        let clearRecentBtn = GreyboardFirstMouseButton(title: "Clear Recent", target: self, action: #selector(clearRecentSymbols))
        clearRecentBtn.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        clearRecentBtn.frame = NSRect(x: bodyW - 184, y: bodyH - 27, width: 84, height: 21)
        styleGlassButton(clearRecentBtn, active: false)
        typecaseContainer.addSubview(clearRecentBtn)

        let backBtn = GreyboardFirstMouseButton(title: "Clipboard", target: self, action: #selector(toggleTypecase))
        backBtn.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        if let upImg = NSImage(systemSymbolName: "chevron.up", accessibilityDescription: "Back to Clipboard") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
            backBtn.image = upImg.withSymbolConfiguration(cfg) ?? upImg
            backBtn.imagePosition = .imageLeading
            backBtn.imageHugsTitle = true
        }
        backBtn.frame = NSRect(x: bodyW - 92, y: bodyH - 27, width: 84, height: 21)
        styleGlassButton(backBtn, active: false)
        typecaseContainer.addSubview(backBtn)

        let catBar = NSView(frame: NSRect(x: 8, y: bodyH - 59, width: bodyW - 16, height: 28))
        catBar.wantsLayer = true
        catBar.layer?.cornerRadius = GreyboardTheme.active.cardRadius
        catBar.layer?.cornerCurve = .continuous
        catBar.layer?.backgroundColor = GreyboardTheme.active.pillBackgroundColor.cgColor
        catBar.layer?.borderWidth = GreyboardTheme.active.pillBorderWidth
        catBar.layer?.borderColor = GreyboardTheme.active.pillBorderColor.cgColor
        typecaseContainer.addSubview(catBar)

        let catCount = CGFloat(GreyboardTypecaseCatalog.categories.count)
        let barInnerW = catBar.bounds.width
        let catBtnW = floor(barInnerW / catCount)
        for (i, cat) in GreyboardTypecaseCatalog.categories.enumerated() {
            let btn = GreyboardFirstMouseButton(title: cat.icon, target: self, action: #selector(categoryTabClicked(_:)))
            btn.isBordered = false
            btn.wantsLayer = true
            btn.identifier = NSUserInterfaceItemIdentifier(cat.id)
            btn.toolTip = cat.title
            btn.font = NSFont.systemFont(ofSize: 13.5, weight: .medium)
            btn.contentTintColor = i == 0 ? .white : NSColor.white.withAlphaComponent(0.58)
            btn.frame = NSRect(x: CGFloat(i) * catBtnW + 2, y: 2, width: catBtnW - 4, height: 24)
            btn.layer?.cornerRadius = 7
            btn.layer?.cornerCurve = .continuous
            btn.layer?.backgroundColor = (i == 0 ? NSColor.white.withAlphaComponent(0.20) : NSColor.clear).cgColor
            catBar.addSubview(btn)
            categoryButtons[cat.id] = btn
        }

        typecaseScrollView = NSScrollView(frame: NSRect(x: 8, y: 24, width: bodyW - 16, height: bodyH - 89))
        typecaseScrollView.drawsBackground = false
        typecaseScrollView.hasVerticalScroller = true
        typecaseScrollView.scrollerStyle = .overlay
        typecaseScrollView.wantsLayer = true
        typecaseScrollView.layer?.cornerRadius = 12
        typecaseScrollView.layer?.cornerCurve = .continuous
        typecaseScrollView.layer?.backgroundColor = NSColor(calibratedWhite: 0.03, alpha: 0.55).cgColor
        typecaseScrollView.layer?.borderWidth = 0.65
        typecaseScrollView.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor

        typecaseMatrixView = GreyboardTypecaseMatrixView(frame: NSRect(x: 0, y: 0, width: bodyW - 16, height: 400))
        typecaseMatrixView.onHoverItem = { [weak self] hovered in
            guard let self = self else { return }
            if let h = hovered {
                let pinHint = self.pinnedSymbols.contains(h.symbol) ? "Pinned • Right-click to Unpin" : "Right-click to Pin"
                self.inspectorLabel.stringValue = "\(h.symbol)  \(h.name)  •  \(pinHint)"
                self.inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.95)
            } else {
                self.inspectorLabel.stringValue = "Click anywhere on tile to type  •  Right-click to Pin"
                self.inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.65)
            }
        }
        typecaseMatrixView.onTogglePin = { [weak self] item in
            self?.togglePin(item)
        }
        typecaseScrollView.documentView = typecaseMatrixView
        typecaseContainer.addSubview(typecaseScrollView)

        typecaseScrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: typecaseScrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            self?.typecaseMatrixView.clearHover()
        }

        inspectorLabel = NSTextField(labelWithString: "Click anywhere on tile to type  •  Right-click to Pin")
        inspectorLabel.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.65)
        inspectorLabel.frame = NSRect(x: 10, y: 5, width: bodyW - 20, height: 15)
        typecaseContainer.addSubview(inspectorLabel)
    }

    func computePinnedAndRecentItems() -> [GreyboardGlyphItem] {
        var result: [GreyboardGlyphItem] = []
        var seen = Set<String>()

        func appendSymbol(_ sym: String) {
            guard !seen.contains(sym),
                  let item = GreyboardTypecaseCatalog.all.first(where: { $0.symbol == sym }) else { return }
            seen.insert(sym)
            result.append(item)
        }

        for sym in pinnedSymbols { appendSymbol(sym) }
        let frequentSorted = usageCounts.filter { $0.value > 0 }.sorted { $0.value > $1.value }.map { $0.key }
        for sym in frequentSorted.prefix(6) { appendSymbol(sym) }
        for sym in recentOrder.prefix(8) { appendSymbol(sym) }

        return result
    }

    func rebuildGrid(query: String) {
        typecaseMatrixView.clearHover()
        typecaseMatrixView.subviews.forEach { $0.removeFromSuperview() }
        categorySectionY.removeAll()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let gridW = typecaseScrollView.bounds.width
        let cols = max(6, Int(floor(gridW / 44.0)))
        let cellW = floor(gridW / CGFloat(cols))
        let cellH: CGFloat = 42
        var y: CGFloat = 10

        func addSection(id: String, title: String, items: [GreyboardGlyphItem]) {
            guard !items.isEmpty else { return }
            categorySectionY[id] = y

            let header = NSTextField(labelWithString: title.uppercased())
            header.font = NSFont.systemFont(ofSize: 9.5, weight: .bold)
            header.textColor = NSColor.white.withAlphaComponent(0.58)
            header.frame = NSRect(x: 10, y: y + 3, width: gridW - 20, height: 13)
            typecaseMatrixView.addSubview(header)
            y += 20

            for (idx, item) in items.enumerated() {
                let col = idx % cols
                let row = idx / cols
                let cellFrame = NSRect(
                    x: CGFloat(col) * cellW,
                    y: y + CGFloat(row) * cellH,
                    width: cellW,
                    height: cellH
                )
                let cell = GreyboardEtchedGlyphCell(
                    frame: cellFrame,
                    item: item,
                    isPinned: pinnedSymbols.contains(item.symbol)
                )
                cell.onPick = { [weak self] picked in
                    self?.pickGlyph(picked)
                }
                typecaseMatrixView.addSubview(cell)
            }

            let rows = Int(ceil(Double(items.count) / Double(cols)))
            y += CGFloat(rows) * cellH + 10
        }

        if !trimmed.isEmpty {
            let matches = GreyboardTypecaseCatalog.all.filter { item in
                item.symbol.lowercased().contains(trimmed)
                || item.name.lowercased().contains(trimmed)
                || item.keywords.lowercased().contains(trimmed)
                || item.codepoint.lowercased().contains(trimmed)
            }
            addSection(id: "search", title: "Matching Symbols (\(matches.count))", items: matches)
        } else {
            let topItems = computePinnedAndRecentItems()
            if !topItems.isEmpty {
                addSection(id: "frequent", title: "Pinned & Recent", items: topItems)
            }
            for cat in GreyboardTypecaseCatalog.categories where cat.id != "frequent" {
                let items = GreyboardTypecaseCatalog.all.filter { $0.category == cat.id }
                addSection(id: cat.id, title: cat.title, items: items)
            }
        }

        typecaseMatrixView.frame = NSRect(x: 0, y: 0, width: gridW, height: max(y + 10, typecaseScrollView.bounds.height))
    }

    @objc private func categoryTabClicked(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        for (k, btn) in categoryButtons {
            let active = (k == id)
            btn.contentTintColor = active ? .white : NSColor.white.withAlphaComponent(0.58)
            btn.layer?.backgroundColor = (active ? NSColor.white.withAlphaComponent(0.20) : NSColor.clear).cgColor
        }
        if let targetY = categorySectionY[id] {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                typecaseScrollView.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
            }
        }
    }

    private func togglePin(_ item: GreyboardGlyphItem) {
        if let idx = pinnedSymbols.firstIndex(of: item.symbol) {
            pinnedSymbols.remove(at: idx)
            inspectorLabel.stringValue = "Unpinned  \(item.symbol)"
        } else {
            pinnedSymbols.append(item.symbol)
            inspectorLabel.stringValue = "Pinned  \(item.symbol)"
        }
        inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        saveStatsAsync()
        refreshRecentBar()
        rebuildGrid(query: getSearchQuery?() ?? "")
    }

    @objc private func clearRecentSymbols() {
        usageCounts.removeAll()
        recentOrder.removeAll()
        saveStatsAsync()
        refreshRecentBar()
        rebuildGrid(query: getSearchQuery?() ?? "")
        inspectorLabel.stringValue = pinnedSymbols.isEmpty
            ? "Cleared recent symbols"
            : "Cleared recent symbols (pinned glyphs kept)"
        inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.90)
    }

    private func pickGlyph(_ item: GreyboardGlyphItem) {
        guard let targetName = GreyboardDirectGlyphInserter.insert(
            item.symbol,
            window: getWindow?(),
            preferredBundleID: getPreferredTargetBundleID?(),
            fallbackApp: lastExternalApp,
            suppressWatcher: { [weak self] cc in
                self?.suppressWatcherChangeCount?(cc)
            }
        ) else {
            inspectorLabel.stringValue = "Click inside a text box first, then pick a symbol"
            inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.70)
            return
        }

        usageCounts[item.symbol, default: 0] += 1
        recentOrder.removeAll { $0 == item.symbol }
        recentOrder.insert(item.symbol, at: 0)
        saveStatsAsync()
        refreshRecentBar()

        inspectorLabel.stringValue = "Typed  \(item.symbol)  into \(targetName)"
        inspectorLabel.textColor = NSColor.white.withAlphaComponent(0.95)

        // No grid rebuild per click: rebuilding ~330 tiles right after a click
        // is wasted work and can swallow the next click. The Pinned & Recent
        // row refreshes when the grid is next opened, searched or pinned.
        pendingGridRefresh?.cancel()
    }

    @objc func toggleTypecase() {
        guard !isPlaqueOpen else { return }
        setTypecaseOpen(!isTypecaseOpen)
    }

    func setTypecaseOpen(_ open: Bool) {
        guard isTypecaseOpen != open, let host = surfaceHost else { return }
        isTypecaseOpen = open
        pendingGridRefresh?.cancel()

        let clipboardControls: [NSView?] = [recentBtn, pinnedBtn, clearBtn, captureLensBtn, symbolToggleBtn, recentBarHost, clipboardScrollView]

        if open {
            for v in clipboardControls {
                v?.isHidden = true
                v?.alphaValue = 1
            }
            pasteAllBtn?.isHidden = true

            rebuildGrid(query: getSearchQuery?() ?? "")
            typecaseContainer.alphaValue = 0
            if typecaseContainer.superview !== host {
                host.addSubview(typecaseContainer)
            }

            let targetApp = GreyboardDirectGlyphInserter.targetApplication(
                preferredBundleID: getPreferredTargetBundleID?(),
                fallbackApp: lastExternalApp
            )
            GreyboardDirectGlyphInserter.handFocusToTarget(from: getWindow?(), to: targetApp) {}

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                typecaseContainer.animator().alphaValue = 1
            }
        } else {
            typecaseMatrixView.clearHover()
            typecaseContainer.removeFromSuperview()
            typecaseMatrixView.subviews.forEach { $0.removeFromSuperview() }

            for v in clipboardControls {
                v?.isHidden = false
                v?.alphaValue = 1
            }
            refreshRecentBar()
            if let gbWin = getWindow?() as? GreyboardWindow {
                gbWin.allowKeyFocus = true
                gbWin.becomesKeyOnlyIfNeeded = false
            }
        }
    }

    func handleSearchQueryChanged(_ query: String, clipboardResultCount: Int) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if isTypecaseOpen {
            rebuildGrid(query: trimmed)
            return
        }

        if !trimmed.isEmpty && clipboardResultCount == 0 {
            let hasGlyph = GreyboardTypecaseCatalog.all.contains {
                $0.name.lowercased().contains(trimmed.lowercased()) || $0.keywords.lowercased().contains(trimmed.lowercased())
            }
            if hasGlyph {
                setTypecaseOpen(true)
            }
        }
    }

    func toggleCrystalPlaque() {
        guard let window = getWindow?(), let host = surfaceHost else { return }
        let shrinking = !isPlaqueOpen
        let curFrame = window.frame
        let startPad: CGFloat = shrinking ? 0 : plaqueTiltPad
        let endPad: CGFloat = shrinking ? plaqueTiltPad : 0
        let visualTopY = curFrame.maxY - startPad
        let centerX = curFrame.midX
        let plaqueWidth = max(240, fullBoardWidth - plaqueWidthTrim)
        let targetVisualW = shrinking ? plaqueWidth : fullBoardWidth
        let targetVisualH = shrinking ? plaqueHeight : fullBoardHeight
        let startVisualW = curFrame.width - startPad * 2.0
        let startVisualH = curFrame.height - startPad * 2.0

        isPlaqueOpen = shrinking

        let foregroundControls: [NSView?] = [
            stayBtn, searchFieldRef, recentBtn, pinnedBtn, clearBtn,
            pasteAllBtn, symbolToggleBtn, recentBarHost, clipboardScrollView
        ]

        if shrinking {
            for v in foregroundControls {
                v?.isHidden = true
                v?.alphaValue = 1
            }
            typecaseContainer.removeFromSuperview()

            // Make host transparent so no dark board shows behind the frosted title card
            host.layer?.backgroundColor = NSColor.clear.cgColor
            host.layer?.borderWidth = 0.0
            host.layer?.masksToBounds = false

            crystalPlaqueView.frame = NSRect(x: 0, y: 0, width: startVisualW, height: startVisualH)
            crystalPlaqueView.alphaValue = 0
            if crystalPlaqueView.superview !== host {
                if let latch = topLatchRef {
                    host.addSubview(crystalPlaqueView, positioned: .below, relativeTo: latch)
                } else {
                    host.addSubview(crystalPlaqueView)
                }
            }

            greyboardLockFrostBlur(window, radius: 42)
        } else {
            crystalPlaqueView.removeFromSuperview()
            host.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
            host.layer?.borderWidth = 0.5
            host.layer?.masksToBounds = true

            stayBtn?.isHidden = false
            searchFieldRef?.isHidden = false
            if isTypecaseOpen {
                if typecaseContainer.superview !== host {
                    host.addSubview(typecaseContainer)
                }
                typecaseContainer.alphaValue = 1
            } else {
                recentBtn?.isHidden = false
                pinnedBtn?.isHidden = false
                clearBtn?.isHidden = false
                symbolToggleBtn?.isHidden = false
                recentBarHost?.isHidden = false
                clipboardScrollView?.isHidden = false
            }

            greyboardLockFrostBlur(window, radius: 30)
        }

        plaqueAnimTimer?.cancel()
        plaqueAnimTimer = nil

        let totalFrames = shrinking ? 10 : 9
        let zeta: Double = shrinking ? 0.50 : 0.68
        let omegaN: Double = shrinking ? 20.5 : 21.5
        let omegaD = omegaN * sqrt(1.0 - zeta * zeta)
        var frameIndex = 0

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + (1.0 / 30.0), repeating: 1.0 / 30.0, leeway: .milliseconds(2))
        timer.setEventHandler { [weak self, weak window] in
            guard let self, let window else {
                timer.cancel()
                return
            }
            frameIndex += 1
            let progress: CGFloat
            if frameIndex >= totalFrames {
                progress = 1.0
            } else {
                let t = Double(frameIndex) / 30.0
                let decay = exp(-zeta * omegaN * t)
                let osc = cos(omegaD * t) + ((zeta * omegaN) / omegaD) * sin(omegaD * t)
                progress = CGFloat(1.0 - decay * osc)
            }
            let curPad = round(startPad + (endPad - startPad) * progress)
            let nextVisW = max(240.0, round(startVisualW + (targetVisualW - startVisualW) * progress))
            let nextVisH = max(72.0, round(startVisualH + (targetVisualH - startVisualH) * progress))
            let nextWinW = nextVisW + curPad * 2.0
            let nextWinH = nextVisH + curPad * 2.0
            let nextOriginX = round(centerX - nextWinW / 2.0)
            let nextOriginY = round(visualTopY + curPad - nextWinH)
            let nextFrame = NSRect(x: nextOriginX, y: nextOriginY, width: nextWinW, height: nextWinH)
            window.setFrame(nextFrame, display: false)

            if shrinking {
                self.crystalPlaqueView.frame = NSRect(x: curPad, y: curPad, width: nextVisW, height: nextVisH)
                self.crystalPlaqueView.alphaValue = min(1.0, CGFloat(frameIndex) / 5.0)
            }
            if let latch = self.topLatchRef {
                latch.frame = NSRect(
                    x: round((nextWinW - latch.frame.width) / 2.0),
                    y: curPad + nextVisH - 35,
                    width: latch.frame.width,
                    height: latch.frame.height
                )
            }
            greyboardLockFrostBlur(window, radius: shrinking ? 42 : 30)
            if frameIndex >= totalFrames {
                window.invalidateShadow()
                self.plaqueAnimTimer?.cancel()
                self.plaqueAnimTimer = nil
            }
        }
        plaqueAnimTimer = timer
        timer.resume()
    }

    func resetIfNeeded() {
        guard isTypecaseOpen || isPlaqueOpen else { return }

        pendingGridRefresh?.cancel()
        plaqueAnimTimer?.cancel()
        plaqueAnimTimer = nil
        isPlaqueOpen = false
        isTypecaseOpen = false
        typecaseMatrixView?.clearHover()

        crystalPlaqueView?.removeFromSuperview()
        typecaseContainer?.removeFromSuperview()
        if let host = surfaceHost {
            host.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
            host.layer?.borderWidth = 0.5
            host.layer?.masksToBounds = true
        }
        if let window = getWindow?() {
            let cur = window.frame
            if abs(cur.width - fullBoardWidth) > 0.5 || abs(cur.height - fullBoardHeight) > 0.5 {
                let restoredX = round(cur.midX - fullBoardWidth / 2.0)
                window.setFrame(NSRect(x: restoredX, y: cur.maxY - fullBoardHeight, width: fullBoardWidth, height: fullBoardHeight), display: false)
            }
        }
        if let latch = topLatchRef {
            latch.layer?.transform = CATransform3DIdentity
            latch.frame = NSRect(
                x: round((fullBoardWidth - latch.frame.width) / 2.0),
                y: fullBoardHeight - 35,
                width: latch.frame.width,
                height: latch.frame.height
            )
        }
        typecaseMatrixView?.subviews.forEach { $0.removeFromSuperview() }

        stayBtn?.isHidden = false
        stayBtn?.alphaValue = 1
        searchFieldRef?.isHidden = false
        searchFieldRef?.alphaValue = 1
        recentBtn?.isHidden = false
        recentBtn?.alphaValue = 1
        pinnedBtn?.isHidden = false
        pinnedBtn?.alphaValue = 1
        clearBtn?.isHidden = false
        clearBtn?.alphaValue = 1
        symbolToggleBtn?.isHidden = false
        symbolToggleBtn?.alphaValue = 1
        recentBarHost?.isHidden = false
        recentBarHost?.alphaValue = 1
        clipboardScrollView?.isHidden = false
        clipboardScrollView?.alphaValue = 1
        refreshRecentBar()

        if let q = getSearchQuery?(), !q.isEmpty {
            clearSearchQuery?()
        }

        if let gbWin = getWindow?() as? GreyboardWindow {
            gbWin.allowKeyFocus = true
            gbWin.becomesKeyOnlyIfNeeded = false
        }

        if let window = getWindow?(), let host = surfaceHost {
            let width = host.bounds.width
            if abs(window.frame.height - fullBoardHeight) > 0.5 {
                let curFrame = window.frame
                let restoredFrame = NSRect(
                    x: curFrame.origin.x,
                    y: curFrame.maxY - fullBoardHeight,
                    width: width,
                    height: fullBoardHeight
                )
                window.setFrame(restoredFrame, display: false)
            }
        }
    }

    func handleEscape() -> Bool {
        if isPlaqueOpen {
            toggleCrystalPlaque()
            return true
        }
        if isTypecaseOpen {
            clearSearchQuery?()
            setTypecaseOpen(false)
            return true
        }
        return false
    }
}

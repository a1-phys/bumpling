import Carbon

/// Finds which physical key makes a character, because layouts differ between countries.
enum KeyboardLayout {
    static func keyCode(for character: String) -> UInt16? {
        (UInt16(0)..<128).first { self.character(for: $0) == character }
    }

    /// What a key types without any modifiers.
    static func character(for code: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            var deadKeys: UInt32 = 0, length = 0
            var output = [UniChar](repeating: 0, count: 4)
            UCKeyTranslate(
                layout, code, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, output.count, &length, &output)
            return String(utf16CodeUnits: output, count: length)
        }
    }
}

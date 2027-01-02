//! What the engine and the overlay agreed on about large pictures, see mac/large.rs.
pub const MAGIC: u64 = u64::from_le_bytes(*b"wplarge1");
/// The address in the engine's note: sixteen digits and the end of the line, or it is still being written.
pub fn address(text: &str) -> Option<usize> {
    let digits = text.strip_suffix('\n').filter(|t| t.len() == 16)?;
    usize::from_str_radix(digits, 16).ok().filter(|a| *a >= 4096 && a % 8 == 0)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_a_finished_note_counts() {
        assert_eq!(MAGIC, 0x3165_6772_616c_7077);
        assert_eq!(address("00000001800a1b20\n"), Some(0x1800a1b20));
        for bad in ["", "\n", "00000001800a1b20", "00000001800a1\n", "0000000000000000\n", "00000001800a1b21\n", "zzzzzzzzzzzzzzzz\n"] { assert_eq!(address(bad), None, "{bad:?}"); }
    }
}

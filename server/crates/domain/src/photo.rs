/// An image format accepted for a candidate photo. SVG stays out: it can carry
/// scripts.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PhotoFormat {
    Jpeg,
    Png,
    Webp,
}

impl PhotoFormat {
    /// Reads the format from the first bytes of the file, never from its name.
    #[must_use]
    pub fn detect(image: &[u8]) -> Option<Self> {
        if image.starts_with(&[0xFF, 0xD8, 0xFF]) {
            Some(Self::Jpeg)
        } else if image.starts_with(b"\x89PNG\r\n\x1a\n") {
            Some(Self::Png)
        } else if image.starts_with(b"RIFF") && image.get(8..12) == Some(b"WEBP") {
            Some(Self::Webp)
        } else {
            None
        }
    }

    #[must_use]
    pub const fn extension(self) -> &'static str {
        match self {
            Self::Jpeg => "jpg",
            Self::Png => "png",
            Self::Webp => "webp",
        }
    }

    #[must_use]
    pub const fn content_type(self) -> &'static str {
        match self {
            Self::Jpeg => "image/jpeg",
            Self::Png => "image/png",
            Self::Webp => "image/webp",
        }
    }
}

#[cfg(test)]
mod tests {
    use super::PhotoFormat;

    #[test]
    fn recognises_each_format_by_its_first_bytes() {
        assert_eq!(
            PhotoFormat::detect(&[0xFF, 0xD8, 0xFF, 0xE0]),
            Some(PhotoFormat::Jpeg)
        );
        assert_eq!(
            PhotoFormat::detect(b"\x89PNG\r\n\x1a\nrest"),
            Some(PhotoFormat::Png)
        );
        assert_eq!(
            PhotoFormat::detect(b"RIFF\0\0\0\0WEBPrest"),
            Some(PhotoFormat::Webp)
        );
    }

    #[test]
    fn refuses_everything_else() {
        for image in [
            &b""[..],
            b"<svg onload=\"alert(1)\">",
            b"GIF89a",
            b"RIFF\0\0\0\0WAVErest",
            b"\0\0\0\0\0\0\0\0WEBP",
            b"RIFF",
        ] {
            assert_eq!(PhotoFormat::detect(image), None);
        }
    }

    #[test]
    fn each_format_has_its_extension_and_content_type() {
        let described = [PhotoFormat::Jpeg, PhotoFormat::Png, PhotoFormat::Webp]
            .map(|format| (format.extension(), format.content_type()));

        assert_eq!(
            described,
            [
                ("jpg", "image/jpeg"),
                ("png", "image/png"),
                ("webp", "image/webp"),
            ]
        );
    }
}

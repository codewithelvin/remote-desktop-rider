use rider_core::i18n::tr;
use std::path::{Path, PathBuf};

pub fn pick_files() -> Vec<PathBuf> {
    rfd::FileDialog::new().set_title(tr("Send files", "Fayl göndər")).pick_files().unwrap_or_default()
}

pub fn save_copy(from: &Path, name: &str) -> std::io::Result<Option<PathBuf>> {
    let mut dialog = rfd::FileDialog::new().set_title(tr("Save as", "Yadda saxla")).set_file_name(name);
    if let Some(dir) = downloads() {
        dialog = dialog.set_directory(dir);
    }
    let Some(to) = dialog.save_file() else { return Ok(None) };
    std::fs::copy(from, &to)?;
    Ok(Some(to))
}

pub fn open(path: &Path) -> std::io::Result<()> {
    open::that_detached(path)
}

pub fn open_link(url: &str) -> std::io::Result<()> {
    if !is_web_link(url) {
        return Err(std::io::Error::new(std::io::ErrorKind::InvalidInput, "only https links are opened"));
    }
    open::that_detached(url)
}

fn is_web_link(url: &str) -> bool {
    url.strip_prefix("https://").is_some_and(|rest| {
        !rest.is_empty()
            && !rest.starts_with('/')
            && !rest.chars().any(|c| c.is_whitespace() || c.is_control() || c == '"')
    })
}

fn downloads() -> Option<PathBuf> {
    let home = std::env::var_os(if cfg!(windows) { "USERPROFILE" } else { "HOME" })?;
    let d = PathBuf::from(home).join("Downloads");
    d.is_dir().then_some(d)
}

#[cfg(test)]
mod tests {
    use super::is_web_link;

    #[test]
    fn release_pages_are_web_links() {
        assert!(is_web_link("https://github.com/codewithelvin/remote-desktop-rider/releases/tag/v0.11.3"));
    }

    #[test]
    fn anything_but_an_https_page_is_refused() {
        for bad in [
            "http://example.com",
            "file:///C:/Windows/System32/calc.exe",
            r"C:\Windows\System32\calc.exe",
            "calc.exe",
            "https://",
            "https:///etc/passwd",
            "https://example.com/a b",
            "https://example.com/\"\" --flag",
            "https://example.com/\n",
            "javascript:alert(1)",
            "",
        ] {
            assert!(!is_web_link(bad), "{bad:?} must not open");
        }
    }
}

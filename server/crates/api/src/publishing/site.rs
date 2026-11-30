use jiff::civil::Date;
use std::{
    io,
    path::{Path, PathBuf},
};
use tokio::fs;

pub const CANDIDATES: &str = "candidates.json";
pub const TODAY: &str = "today.json";
pub const LIVE: &str = "live.json";
pub const HISTORY: &str = "history.json";
pub const SHIFTS: &str = "shifts.json";
const DAYS: &str = "days";
const PHOTOS: &str = "photos";

/// The directory that Caddy serves and that Cloudflare caches.
#[derive(Debug, Clone)]
pub struct PublicSite {
    root: PathBuf,
}

impl PublicSite {
    #[must_use]
    pub fn new(public_dir: &Path) -> Self {
        Self {
            root: public_dir.join("v1"),
        }
    }

    /// Replaces a file in one step: a reader gets the old version or the new
    /// one, never half a file.
    ///
    /// # Errors
    ///
    /// Fails if the disk refuses the file.
    pub async fn write(&self, name: &str, content: &[u8]) -> io::Result<()> {
        let path = self.root.join(name);
        fs::create_dir_all(path.parent().unwrap_or(&self.root)).await?;
        let draft = path.with_extension("tmp");
        fs::write(&draft, content).await?;
        fs::rename(&draft, &path).await
    }

    /// Writes the detail of a day.
    ///
    /// # Errors
    ///
    /// Fails if the disk refuses the file.
    pub async fn write_day(&self, day: Date, content: &[u8]) -> io::Result<()> {
        self.write(&format!("{DAYS}/{day}.json"), content).await
    }

    /// Writes a photo under the name that `candidates.json` gives it.
    ///
    /// # Errors
    ///
    /// Fails if the disk refuses the file.
    pub async fn write_photo(&self, file: &str, content: &[u8]) -> io::Result<()> {
        self.write(&format!("{PHOTOS}/{file}"), content).await
    }

    /// The published content of a file, if it exists.
    pub async fn read(&self, name: &str) -> Option<Vec<u8>> {
        fs::read(self.root.join(name)).await.ok()
    }

    /// Removes the photos that the published list no longer names.
    ///
    /// # Errors
    ///
    /// Fails if the disk refuses a removal.
    pub async fn keep_only_photos(&self, files: &[String]) -> io::Result<()> {
        let folder = self.root.join(PHOTOS);
        fs::create_dir_all(&folder).await?;
        let mut entries = fs::read_dir(&folder).await?;
        while let Some(entry) = entries.next_entry().await? {
            if !files.iter().any(|file| entry.file_name() == file.as_str()) {
                fs::remove_file(entry.path()).await?;
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::{PublicSite, TODAY};
    use jiff::civil::{self, Date};
    use std::fs;
    use tempfile::{TempDir, tempdir};

    fn site() -> (TempDir, PublicSite) {
        let folder = tempdir().unwrap();
        let site = PublicSite::new(folder.path());
        (folder, site)
    }

    fn date() -> Date {
        civil::date(2027, 1, 12)
    }

    #[tokio::test]
    async fn files_land_under_the_version_of_the_api() {
        let (folder, site) = site();

        site.write(TODAY, b"content").await.unwrap();

        let file = folder.path().join("v1/today.json");
        assert_eq!(fs::read(file).unwrap(), b"content");
    }

    #[tokio::test]
    async fn writing_again_replaces_the_file_and_leaves_no_draft() {
        let (folder, site) = site();

        site.write(TODAY, b"old").await.unwrap();
        site.write(TODAY, b"new").await.unwrap();

        assert_eq!(site.read(TODAY).await.unwrap(), b"new");
        assert_eq!(fs::read_dir(folder.path().join("v1")).unwrap().count(), 1);
    }

    #[tokio::test]
    async fn days_and_photos_have_their_own_folders() {
        let (folder, site) = site();

        site.write_day(date(), b"day").await.unwrap();
        site.write_photo("abc.jpg", b"photo").await.unwrap();

        let file = |name: &str| fs::read(folder.path().join("v1").join(name)).unwrap();
        assert_eq!(file("days/2027-01-12.json"), b"day");
        assert_eq!(file("photos/abc.jpg"), b"photo");
    }

    #[tokio::test]
    async fn a_missing_file_reads_as_nothing() {
        let (_folder, site) = site();

        assert_eq!(site.read(TODAY).await, None);
    }

    #[tokio::test]
    async fn a_refused_write_is_reported() {
        let folder = tempdir().unwrap();
        fs::write(folder.path().join("v1"), b"a file in the way").unwrap();
        let site = PublicSite::new(folder.path());

        assert!(site.write(TODAY, b"content").await.is_err());
    }

    #[tokio::test]
    async fn only_the_named_photos_stay() {
        let (_folder, site) = site();
        site.write_photo("kept.jpg", b"photo").await.unwrap();
        site.write_photo("old.jpg", b"photo").await.unwrap();

        site.keep_only_photos(&["kept.jpg".to_owned()])
            .await
            .unwrap();

        assert!(site.read("photos/kept.jpg").await.is_some());
        assert_eq!(site.read("photos/old.jpg").await, None);
    }

    #[tokio::test]
    async fn keeping_photos_works_before_the_first_photo() {
        let (_folder, site) = site();

        site.keep_only_photos(&[]).await.unwrap();
    }
}

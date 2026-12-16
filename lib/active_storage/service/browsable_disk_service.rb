require "active_storage/service/disk_service"

# The Disk service with the originals' folder (P-05, ADR-0006 § Amendment): a key that is a path
# (`2026/12/meetings/ata.vtt`) is stored at that path under the root, so the folder reads by year and month. Active
# Storage's own random keys keep the two-level folders it shards them into, so files stored before stay where they are.
class ActiveStorage::Service::BrowsableDiskService < ActiveStorage::Service::DiskService
  private
    def folder_for(key)
      key.include?("/") ? "" : super
    end
end

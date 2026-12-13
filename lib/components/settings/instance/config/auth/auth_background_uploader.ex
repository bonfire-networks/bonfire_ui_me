defmodule Bonfire.UI.Me.AuthBackgroundUploader do
  @moduledoc "Uploader for auth page background images. Stores without resizing to preserve full resolution."

  use Bonfire.Files.Definition

  @versions [:default]

  def transform(:default, _), do: :noaction

  def prefix_dir, do: "banners"

  @impl true
  def allowed_media_types do
    ["image/png", "image/jpeg", "image/gif", "image/svg+xml", "image/webp", "image/tiff"]
  end

  @impl true
  # 0.5 MB, as the image is stored as it is. Not set by the image upload limit (`Bonfire.Files.ServingSize`) or the old `max_user_images_file_size` setting; to allow more, change this value
  def max_file_size, do: 0.5 |> Bonfire.Files.normalise_size() |> round()
end

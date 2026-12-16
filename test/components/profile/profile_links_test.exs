defmodule Bonfire.UI.Me.ProfileLinksTest do
  use Bonfire.UI.Me.ConnCase, async: true

  import Phoenix.LiveViewTest
  alias Bonfire.UI.Me.ProfileLinksLive

  doctest ProfileLinksLive
  doctest Bonfire.UI.Me.ProfileItemLive

  test "missing and blank websites render no section" do
    for website <- [nil, "", " \n "] do
      html =
        render_component(&ProfileLinksLive.render/1,
          user: %{profile: %{website: website}},
          aliases: []
        )

      refute html =~ "profile-links"
      refute html =~ "Also on"
    end
  end

  test "website-only profiles show the destination without an account heading" do
    url = Faker.Internet.url()

    html =
      render_component(&ProfileLinksLive.render/1, user: %{profile: %{website: url}}, aliases: [])

    assert html =~ "profile-websites"
    assert html =~ url
    refute html =~ "profile-also-on"
    refute html =~ "<details"
    refute html =~ "render_error"
  end

  test "external aliases show their label and URL without an empty account section" do
    url = "https://example.org/research"

    aliases = [
      %{
        edge: %{
          object: %{
            media_type: "website",
            path: url,
            metadata: %{"name" => "Research", "verified" => ["profile-a"]}
          }
        }
      }
    ]

    html =
      render_component(&ProfileLinksLive.render/1,
        user: %{id: "profile-a", profile: %{website: nil}},
        aliases: aliases
      )

    assert html =~ "Research"
    assert html =~ "example.org/research"
    assert html =~ "Verified link"
    refute html =~ "profile-also-on"
    refute html =~ "<details"
    refute html =~ "render_error"
  end

  test "a link is verified only on the profile of a user it is verified for" do
    link = fn metadata ->
      [
        %{
          edge: %{
            object: %{
              media_type: "website",
              path: "https://example.org/shared",
              metadata: metadata
            }
          }
        }
      ]
    end

    render = fn user_id, metadata ->
      render_component(&ProfileLinksLive.render/1,
        user: %{id: user_id, profile: %{website: nil}},
        aliases: link.(metadata)
      )
    end

    rel_me = %{"name" => "Shared", "rel_me" => %{"urls" => [], "verified" => ["profile-a"]}}
    provider = %{"name" => "Shared", "verified" => ["profile-a"]}

    for metadata <- [rel_me, provider] do
      assert render.("profile-a", metadata) =~ "Verified link"
      refute render.("profile-b", metadata) =~ "Verified link"
    end

    # a link verified before the list existed is verified for nobody
    legacy = %{"name" => "Shared", "verified" => true, "rel_me" => %{"verified" => true}}
    refute render.("profile-a", legacy) =~ "Verified link"
  end

  test "website and additional links share an always-visible list and retain verification" do
    website = Faker.Internet.url()
    url = "https://example.org/research"

    aliases = [
      %{
        edge: %{
          object: %{
            media_type: "website",
            path: url,
            metadata: %{"name" => "Research", "verified" => ["profile"]}
          }
        }
      }
    ]

    html =
      render_component(&ProfileLinksLive.render/1,
        user: %{id: "profile", profile: %{website: website}},
        aliases: aliases
      )

    document = Floki.parse_document!(html)

    assert [] == Floki.find(document, "details, summary")
    assert Floki.find(document, "dl dt") |> Enum.map(&Floki.text/1) == ["Website", "Research"]
    assert Floki.find(document, "dl") |> Floki.text() =~ "Verified link"
    assert [_] = Floki.find(document, "dl dd a[href='#{url}']")
    assert [_] = Floki.find(document, "dl dd a[href='#{website}']")
  end

  test "a linked ORCID shows a link to orcid.org" do
    url = "https://orcid.org/0000-0002-1825-0097"

    aliases = [
      %{
        edge: %{
          object: %Bonfire.Files.Media{
            media_type: "orcid",
            path: url,
            metadata: %{"name" => "ORCID", "verified" => true}
          }
        }
      }
    ]

    html =
      render_component(&ProfileLinksLive.render/1,
        user: %{profile: %{website: nil}},
        aliases: aliases
      )

    document = Floki.parse_document!(html)
    assert [_] = Floki.find(document, "dl dd a[href='#{url}']")
    assert html =~ "ORCID"
  end

  test "joined date is the first information row even without links" do
    html =
      render_component(&ProfileLinksLive.render/1,
        user: nil,
        aliases: [],
        joined_date: ~D[2020-03-30]
      )

    document = Floki.parse_document!(html)
    assert Floki.find(document, "dl > div:first-child dt") |> Floki.text() == "Joined"

    assert [_] =
             Floki.find(document, "[data-role=profile_joined_date] time[datetime='2020-03-30']")

    refute html =~ "<details"
  end

  test "blank aliases do not leave a wrapper" do
    aliases = [%{edge: %{object: %{media_type: "website", path: " ", metadata: %{}}}}]
    html = render_component(&ProfileLinksLive.render/1, user: nil, aliases: aliases)
    refute html =~ "profile-links"
  end

  test "accounts and websites are separated while preserving their order" do
    account = %{
      id: "account",
      profile: %{name: "Name"},
      character: %{id: "character", username: "name@example.org"}
    }

    aliases = [
      %{edge: %{object: account}},
      %{
        edge: %{
          object: %{
            media_type: "website",
            path: " ",
            metadata: %{"url" => "https://example.org", "name" => "Website"}
          }
        }
      }
    ]

    assert {[%{href: "https://example.org", label: "Website"}], [^account]} =
             ProfileLinksLive.group_links(nil, aliases)

    assert {[], [^account]} = ProfileLinksLive.group_links(nil, Enum.take(aliases, 1))
  end

  test "a link preview (media_type link) is labelled by its Open Graph type, else by its media_type" do
    aliases = [
      %{
        edge: %{
          object: %{
            media_type: "link",
            path: "https://example.org",
            metadata: %{"facebook" => %{"type" => "website"}}
          }
        }
      },
      %{
        edge: %{
          object: %{media_type: "orcid", path: "https://orcid.org/0000", metadata: %{}}
        }
      }
    ]

    assert {[%{label: "Website"}, %{label: "Orcid"}], []} =
             ProfileLinksLive.group_links(nil, aliases)
  end
end

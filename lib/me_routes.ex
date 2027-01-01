defmodule Bonfire.UI.Me.Routes do
  # @behaviour Bonfire.UI.Common.RoutesModule

  defmacro __using__(_) do
    quote do
      pipeline :early_hints_authed do
        plug PlugEarlyHints, paths: Bonfire.UI.Common.Routes.early_hints_authed()
      end

      # loads the current user if there is one in the session, and lets a guest through: the conn counterpart of the `Bonfire.UI.Me.LivePlugs.LoadCurrentUser` on_mount, for controller routes whose answer follows what the viewer may read
      pipeline :load_current_user do
        plug(Bonfire.UI.Me.Plugs.LoadCurrentUser)
      end

      # for the feeds (Atom, RSS, ics...), which readers fetch without a cookie: the user from a valid `?token=` for the route's feed name and, when its URL has one, its subject (`:param`), else from the session (never both), and the response private when there is a user. Two pipelines rather than one, since a pipeline's plug options are fixed
      pipeline :load_current_user_or_uri_token do
        plug(Bonfire.UI.Me.Plugs.LoadCurrentUserFromURIAuthToken, scope_param: "param")
        plug(Bonfire.UI.Common.CacheControlPlug)
      end

      # the same for the Markdown downloads: one name, `markdown`, to rotate, and each token only works on the object (`:id`) it was signed for
      pipeline :load_current_user_or_markdown_uri_token do
        plug(Bonfire.UI.Me.Plugs.LoadCurrentUserFromURIAuthToken,
          feed: "markdown",
          scope_param: "id"
        )

        plug(Bonfire.UI.Common.CacheControlPlug)
      end

      scope "/account", Bonfire.UI.Me do
        pipe_through([:throttle_forms, :browser, :load_current_user])
        get "/verify", AccountVerificationController, :verify, as: :sudo_verify

        post "/verify/password", AccountVerificationController, :password,
          as: :sudo_verify_password

        post "/verify/send_email", AccountVerificationController, :send_email,
          as: :sudo_verify_send_email

        get "/confirm", AccountVerificationController, :confirm, as: :sudo_confirm
        post "/confirm", AccountVerificationController, :execute, as: :sudo_confirm_execute
      end

      pipeline :guest_only do
        plug(Bonfire.UI.Me.Plugs.GuestOnly)
      end

      pipeline :user_required do
        plug PlugEarlyHints, paths: Bonfire.UI.Common.Routes.early_hints_authed()

        plug(Bonfire.UI.Me.Plugs.LoadCurrentUser)
        plug(Bonfire.UI.Me.Plugs.UserRequired)
      end

      # similar to :user_required but returns error in JSON instead of redirecting, for API routes that require a user
      pipeline :require_authenticated_user do
        plug(Bonfire.UI.Me.Plugs.LoadCurrentUser)
        plug(Bonfire.UI.Me.Plugs.UserRequired, json: true)
      end

      # requires an authenticated user SESSION but does NOT load the full user struct from the DB
      # (for hot endpoints like tag/@mention autocomplete) — assigns only `:current_user_id`
      pipeline :user_session_required do
        plug(Bonfire.UI.Me.Plugs.UserSessionRequired)
      end

      pipeline :account_required do
        plug PlugEarlyHints, paths: Bonfire.UI.Common.Routes.early_hints_authed()

        # plug(Bonfire.UI.Me.Plugs.LoadCurrentAccount)
        # ^ no need to call LoadCurrentAccount if also calling LoadCurrentUser
        plug(Bonfire.UI.Me.Plugs.LoadCurrentUser)

        # ^ because even though we only required the account we may want to know the user, and also we prefer having the account within `current_user` in assigns
        plug(Bonfire.UI.Me.Plugs.AccountRequired)
      end

      pipeline :admin_required do
        plug(Bonfire.UI.Me.Plugs.LoadCurrentUser)
        plug(Bonfire.UI.Me.Plugs.AdminRequired)
      end

      # pages for people who can configure the instance (`Bonfire.Common.Settings.can_configure_instance?/1`), behind `:account_required`
      pipeline :instance_configure_required do
        plug(Bonfire.UI.Me.Plugs.InstanceConfigureRequired)
      end

      # the same check, then the page renders as a visitor sees it (the site design preview)
      pipeline :instance_preview_as_guest do
        plug(Bonfire.UI.Me.Plugs.InstanceConfigureRequired, as_guest: true)
      end

      # pages anyone can view
      scope "/", Bonfire.UI.Me do
        pipe_through(:browser)

        live("/error", ErrorLive, as: :error)
        live("/error/:code", ErrorLive, as: :error)

        # order matters!
        live("/@:username/:tab", ProfileLive, as: Bonfire.Data.Identity.User)
        live("/@:username/:tab/:extra", ProfileLive, as: Bonfire.Data.Identity.User)
        live("/@:username", ProfileLive, as: Bonfire.Data.Identity.User)
        # live("/user/", ProfileLive, as: Bonfire.Data.Identity.User)

        live("/user/@:username", ProfileLive)
        live("/user/:id", ProfileLive, as: :user_profile)
        # live("/user/:username", ProfileLive, as: :user_profile)
        live("/user/:username/:tab", ProfileLive, as: :user_profile)

        live("/profile/:id", ProfileLive)
        live("/@:id", ProfileLive, as: Bonfire.Data.Social.Profile)
        live("/@:id", ProfileLive, as: Bonfire.Data.Identity.Character)
        live("/character/:id", CharacterLive)
        live("/username/:username", CharacterLive, as: Bonfire.UI.Me.CharacterLive)
        # live("/profile/:username", CharacterLive, as: Bonfire.Data.Social.Profile)
        # live("/character/:username", CharacterLive, as: Bonfire.Data.Identity.Character)
      end

      # controller pages anyone can view, which don't load the user, so the locale comes from the browser
      scope "/", Bonfire.UI.Me do
        pipe_through(:browser_guest)

        get "/settings/deleted/account/:id", DeletedController, :account
        get "/settings/deleted/user/:id", DeletedController, :user
        get "/settings/deleted/:type/:id", DeletedController, :other

        # where a form post goes when it ends at another site or app
        get Bonfire.UI.Common.ExternalForward.path(), ExternalForwardController, :show
      end

      # pages anyone can view, with throttling
      scope "/", Bonfire.UI.Me do
        pipe_through([:throttle_forms, :browser_guest])

        resources("/login/forgot-password", ForgotPasswordController,
          only: [:index, :create],
          as: :forgot_password
        )

        # the passwordless login form posts here: some password managers won't fill a form whose action mentions "forgot"
        post("/login/email", ForgotPasswordController, :create)

        resources(
          "/login/forgot-password/:login_token",
          ForgotPasswordController,
          only: [:index]
        )

        # opening a reset link (GET) only shows a page. Its button posts here, which uses the token up. Not guest-only: a signed-in person can be asked to verify by email.
        post("/login/forgot-password/:login_token", ForgotPasswordController, :redeem)

        # sign-in links have their own page, apart from password reset above
        get("/login/email/:login_token", LoginLinkController, :show)
        post("/login/email/:login_token", LoginLinkController, :redeem)
      end

      # LiveView pages anyone can view, with throttling: their on_mount sets the locale, so they stay on :browser
      scope "/", Bonfire.UI.Me do
        pipe_through([:throttle_forms, :browser])

        live("/users", UsersDirectoryLive)
        live("/users/instance/:instance", UsersDirectoryLive, as: Bonfire.Data.ActivityPub.Peer)
        live("/users/instance/:display_name/:instance", UsersDirectoryLive)
        live("/known_instances", InstancesDirectoryLive)

        # NOTE: commented out because it generates /signup/email/confirm/:id/:id (double :id)
        # since resources already adds :id for show action. Line 114 provides the correct route.
        # resources("/signup/email/confirm/:id", ConfirmEmailController, only: [:show])
      end

      # pages only guests can view, with throttling
      scope "/", Bonfire.UI.Me do
        pipe_through([:throttle_forms, :browser, :guest_only])
        # throttling POST to the routes below

        resources("/signup", SignupController,
          only: [:index, :create],
          as: :signup
        )

        # alias for Masto clients
        resources("/auth/sign_up", SignupController,
          only: [:index, :create],
          as: :signup
        )

        resources("/signup/invitation/:invite", SignupController,
          only: [:index, :create],
          as: :invite
        )

        resources("/signup/email/confirm", ConfirmEmailController, only: [:index, :create, :show])

        # opening the emailed link (GET) only shows a Confirm page, so a mail scanner opening it can't use up the token. The button posts here.
        post("/signup/email/confirm/:id", ConfirmEmailController, :redeem)

        # tell the browser to preload the LiveView JS when logging in
        pipe_through(:early_hints_authed)

        resources("/login", LoginController, only: [:index, :create], as: :login)

        resources("/login/:login_token", LoginController, only: [:index])

        live("/remote_interaction", RemoteInteractionLive, as: :remote_interaction)

        # TODO: also have a path for remote interaction for logged in users who have another identity they want to use?
      end

      scope "/", Bonfire do
        pipe_through(:browser)
        pipe_through(:account_required)

        live("/settings/extensions/diff", UI.Common.ExtensionDiffLive)
        live("/settings/extensions/code/:module", UI.Common.ViewCodeLive)
        live("/settings/extensions/code/:module/:function", UI.Common.ViewCodeLive)
      end

      # pages you need an account to view
      scope "/", Bonfire.UI.Me do
        pipe_through(:browser)
        pipe_through(:account_required)

        resources("/switch-user", SwitchUserController,
          only: [:index, :show],
          as: :switch_user
        )

        # live "/account/password/change", ChangePasswordLive
        resources("/account/password/change", ChangePasswordController,
          only: [:index, :create],
          as: :change_password
        )

        resources("/account/email/change", ChangeEmailController,
          only: [:index, :create],
          as: :change_email
        )

        # get "/settings/export/csv/:type", ExportController, :csv_download
        # get "/settings/export/json/:type", ExportController, :json_download
        # get "/settings/export/binary/:type/:ext", ExportController, :binary_download
        # get "/settings/export/archive", ExportController, :archive_export
        # get "/settings/export/archive_download", ExportController, :archive_download

        live("/settings", SettingsLive, :user, as: :settings)

        live("/settings/account", SettingsLive, :account, as: :account_settings)
        live("/settings/account/:tab", SettingsLive, :account, as: :account_settings)
        live("/settings/account/:tab/:id", SettingsLive, :account, as: :account_settings)
        live("/settings/account/:tab/:id/:section", SettingsLive, :account, as: :account_settings)

        # the site design Studio, full-screen, before `/settings/instance/:tab` which would otherwise take it
        scope "/settings/instance/site" do
          pipe_through(:instance_configure_required)
          live("/", SiteStudioLive, :instance, as: :site_studio)
        end

        # the guest Home rendered as a visitor sees it, framed by the Studio
        scope "/settings/instance/site/preview" do
          pipe_through(:instance_preview_as_guest)
          live("/", SiteStudioHomePreviewLive, :preview, as: :site_preview)
        end

        # the dashboard a new member starts with, framed by the setup page that chooses its widgets
        scope "/settings/instance/dashboard/preview" do
          pipe_through(:instance_configure_required)
          live("/", InstanceDashboardPreviewLive, :preview, as: :dashboard_preview)
        end

        # a new instance's first choices, where its founder is taken from the dashboard
        scope "/settings/instance/setup" do
          pipe_through(:instance_configure_required)
          live("/", InstanceSetupLive, :instance, as: :instance_setup)
          live("/pages", InstanceSetupPagesLive, :instance, as: :instance_setup_pages)
          live("/invite", InstanceSetupInviteLive, :instance, as: :instance_setup_invite)
        end

        live("/settings/instance", InstanceSettingsLive, :instance, as: :instance_settings)
        live("/settings/instance/:tab", InstanceSettingsLive, :instance, as: :instance_settings)

        live("/settings/instance/:tab/:id", InstanceSettingsLive, :instance,
          as: :instance_settings
        )

        live("/settings/instance/:tab/:id/:section", InstanceSettingsLive, :instance,
          as: :instance_settings
        )

        # resources "/settings/account/delete", AccountDeleteController, only: [:index, :create]

        resources("/logout", LogoutController, only: [:index, :create])
      end

      # pages that required an account, with throttling
      scope "/", Bonfire.UI.Me do
        pipe_through([:throttle_forms, :browser, :account_required])

        resources("/create-user", CreateUserController,
          only: [:index, :create],
          as: :create_user
        )
      end

      # pages you need to view as a user
      scope "/", Bonfire.UI.Me do
        pipe_through(:browser)
        pipe_through(:user_required)

        # step 2 of organisation-profile creation: invite co-managers (reuses the Team Profiles component)
        live("/create-user/team", CreateUserTeamLive, as: :create_user_team)

        live("/user", ProfileLive, as: Bonfire.Data.Identity.User)
        live("/profile", ProfileLive, as: Bonfire.Data.Identity.User)
        live("/blocked", BlockedLive)
        live("/silenced", SilencedLive)
        live("/ghosted", GhostedLive)
        live("/allowlisted", AllowlistedLive)
        #  used for testing
        live("/feed/user_activities", ProfileLive, as: :user_activities)

        live("/settings/user/:tab", SettingsLive, :user, as: :user_settings)
        live("/settings/user/:tab/:id", SettingsLive, :user, as: :user_settings)
        live("/settings/user/:tab/:id/:section", SettingsLive, :user, as: :user_settings)

        live("/user/circles", CirclesLive)

        # resources "/settings/user/delete", UserDeleteController, only: [:index, :create]
      end

      # pages only admins can view
      scope "/", Bonfire.UI.Me do
        pipe_through(:browser)
        pipe_through(:admin_required)

        # live("/settings/", SettingsLive, as: :admin_settings)

        get "/settings/export/archive_delete", ExportController, :archive_delete
      end
    end
  end
end

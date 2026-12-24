defmodule DialectPouch.Mailer do
  use Swoosh.Mailer, otp_app: :dialect_pouch

  @doc """
  Whether mail can be sent. Production has no mail service: it is left with the
  `Local` adapter, whose storage is off there. Everything that needs mail is
  hidden until another adapter is configured.
  """
  def enabled? do
    Application.fetch_env!(:dialect_pouch, __MODULE__)[:adapter] != Swoosh.Adapters.Local or
      Application.get_env(:swoosh, :local, true)
  end
end

defmodule DialectPouchWeb.ErrorHTML do
  @moduledoc """
  This module is invoked by your endpoint in case of errors on HTML requests.

  See config/config.exs.
  """
  use DialectPouchWeb, :html

  # 404.html.heex and 500.html.heex say what happened and where to go next.
  embed_templates "error_html/*"

  # Any other status is a plain text page based on the template name,
  # e.g. "403.html" becomes "Forbidden".
  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end

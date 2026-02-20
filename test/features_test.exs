defmodule ElixirAcpSdk.FeaturesTest do
  use ExUnit.Case, async: true

  alias ElixirAcpSdk.Features

  test "normalizes and expands unstable umbrella" do
    features = Features.normalize([:unstable])

    assert :unstable_cancel_request in features
    assert :unstable_session_fork in features
    assert :unstable_session_info_update in features
    assert :unstable_session_list in features
    assert :unstable_session_model in features
    assert :unstable_session_resume in features
    assert :unstable_session_usage in features
  end

  test "enables granular features from strings" do
    features = Features.normalize(["unstable_session_model"])

    assert Features.enabled?(features, :unstable_session_model)
    refute Features.enabled?(features, :unstable_session_list)
  end
end

require "test_helper"

class DashboardTest < ActionDispatch::IntegrationTest
  test "a browser is sent to sign in" do
    get "/dashboard", headers: { "Accept" => "text/html" }
    assert_redirected_to %r{/auth/shakha/\?return_to=%2Fdashboard}
  end

  test "fetch gets a 401" do
    get "/dashboard", headers: { "Accept" => "*/*" }
    assert_response :unauthorized
  end

  test "signing in with Google shows the dashboard" do
    shakha_complete_sign_in(:google, email: "ada@example.com", name: "Ada", return_to: "/dashboard")
    assert_redirected_to %r{/dashboard}

    get "/dashboard", headers: { "Accept" => "text/html" }
    assert_response :success
    assert_select "p", /ada@example.com/
    assert_select "li", /this one/
  end

  test "signing out ends the session" do
    shakha_complete_sign_in(:google)
    delete "/auth/shakha/sign_out", params: { return_to: "/" }
    assert_redirected_to "/"

    get "/dashboard", headers: { "Accept" => "text/html" }
    assert_response :redirect
  end
end

// Remote Command WOTC v0.6.3 - top-center main-menu layout only.
// Both buttons appear side by side at the top center of UIFinalShell.
// All bridge commands, AML integration, Steam invites, and auto-launch behavior
// remain unchanged from v0.6.2.
class UIScreenListener_RemoteCommandWOTC extends UIScreenListener;

simulated event OnInit(UIScreen Screen)
{
    local UIButton InviteButton;
    local UIButton DownloadButton;

    if (Screen == none || !Screen.IsA('UIFinalShell'))
        return;

    InviteButton = Screen.Spawn(class'UIButton', Screen);
    if (InviteButton != none)
    {
        InviteButton.InitButton('RemoteCommandOpenInvites', "REMOTE COMMAND - INVITES", OnOpenInvites);
        // Top center anchor + top center origin centers the button by its midpoint.
        // Two 260 px buttons with a 12 px gap: centers at -136 and +136.
        InviteButton.SetOrigin(class'UIUtilities'.const.ANCHOR_TOP_CENTER);
        InviteButton.SetAnchor(class'UIUtilities'.const.ANCHOR_TOP_CENTER);
        InviteButton.SetPosition(-136, 74);
        InviteButton.SetSize(260, 42);
    }

    DownloadButton = Screen.Spawn(class'UIButton', Screen);
    if (DownloadButton != none)
    {
        DownloadButton.InitButton('RemoteCommandDownload', "DOWNLOAD REMOTE COMMAND", OnDownload);
        DownloadButton.SetOrigin(class'UIUtilities'.const.ANCHOR_TOP_CENTER);
        DownloadButton.SetAnchor(class'UIUtilities'.const.ANCHOR_TOP_CENTER);
        DownloadButton.SetPosition(136, 74);
        DownloadButton.SetSize(260, 42);
    }
}

simulated function OnOpenInvites(UIButton Button)
{
    class'RemoteCommandBridgeRequest'.static.RequestInvitePanel();
}

simulated function OnDownload(UIButton Button)
{
    class'RemoteCommandBridgeRequest'.static.RequestDownloadPage();
}

defaultproperties
{
    ScreenClass = none
}

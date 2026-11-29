// Remote Command: Windows companion requests. Values are stored in the user INI.
// Do NOT add config properties to defaultproperties (avoids compiler warnings).
class RemoteCommandBridgeRequest extends Object config(RemoteCommandBridge);

var config int RequestNumber;
var config string Command;

static function IssueBridgeCommand(string NewCommand)
{
    if (default.RequestNumber >= 2000000000)
        default.RequestNumber = 1;
    else
        default.RequestNumber = default.RequestNumber + 1;

    default.Command = NewCommand;
    class'RemoteCommandBridgeRequest'.static.StaticSaveConfig();
    `LOG("Remote Command WOTC: local command requested",, 'RemoteCommandWOTC');
}

static function RequestInvitePanel()
{
    IssueBridgeCommand("OPEN_INVITES");
}

static function RequestDownloadPage()
{
    IssueBridgeCommand("OPEN_DOWNLOAD_PAGE");
}

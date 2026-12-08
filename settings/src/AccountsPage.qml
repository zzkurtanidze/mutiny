import QtQuick

Sheet {
  id: page
  title: "users & accounts"
  readonly property var s: people.s
  note: s.user ? "signed in as " + s.user : ""

  Group {
    title: "your account"
    Line {
      key: "full name"
      title: "full name"
      value: page.s.name || ""
      valueColor: theme.foreground
      button: page.s.name ? "change" : "add"
      onActivated: root.ask("your full name", { text: page.s.name || "", hint: "asks for your password" }, function(name) { people.setName(name) })
    }
    Fact { title: "username"; value: page.s.user || "" }
    Fact { title: "administrator"; note: "can change system settings"; value: page.s.admin ? "yes" : "no" }
    Line { title: "password"; value: "••••••••"; button: "change"; onActivated: people.password() }
  }

  Group {
    title: "git"; note: "the name and email on your commits"
    Line {
      key: "git name"
      title: "name"
      value: page.s.gitName || ""
      valueColor: theme.foreground
      button: page.s.gitName ? "change" : "add"
      onActivated: root.ask("name on your commits", { text: page.s.gitName || "" }, function(v) { people.setGit("user.name", v) })
    }
    Line {
      key: "git email"
      title: "email"
      value: page.s.gitEmail || ""
      valueColor: theme.foreground
      button: page.s.gitEmail ? "change" : "add"
      onActivated: root.ask("email on your commits", { text: page.s.gitEmail || "" }, function(v) { people.setGit("user.email", v) })
    }
  }

  Group {
    title: "online accounts"
    Line {
      title: "github"
      value: page.s.githubAvailable === false ? "not installed" : page.s.github ? "signed in as " + page.s.github : ""
      valueColor: page.s.github ? theme.accent : Qt.alpha(theme.foreground, 0.62)
      button: page.s.githubAvailable === false ? "" : page.s.github ? "manage" : "sign in"
      faded: page.s.githubAvailable === false
      onActivated: if (page.s.githubAvailable !== false) people.github()
    }
  }
}

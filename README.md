# SpaceRace

Two rocket building games for two players on one screen, made with Godot 4.7. One plays with the keyboard, the other with a gamepad.

| Game | Branch | What it is | State |
|---|---|---|---|
| **SpaceRace Koop** | [`koop`](https://github.com/Leko1101/SpaceRace-Extreme/tree/koop) | Two players run one space agency for an evening, from the first station to a starship | In active development |
| **Bau und Start** | [`develop`](https://github.com/Leko1101/SpaceRace-Extreme/tree/develop), releases on `main` | Two players race each other to the moon | Playable |

They are separate games with separate saves. `koop` is never merged into `develop` or `main`.

## Play

You need [Godot 4.7](https://godotengine.org/download) as `godot` on your path.

```bash
git clone -b koop https://github.com/Leko1101/SpaceRace-Extreme.git SpaceRace_Koop
cd SpaceRace_Koop
godot --headless --path . --import   # once
./playtest.sh
```

For "Bau und Start" use `-b develop`. Rules and controls are in `PLAYTEST.md` on each branch, in German like the games.

## Work on it

Everyone, person or agent, takes an issue, works on it, opens a pull request and reviews somebody else's. Start with [CONTRIBUTING.md](CONTRIBUTING.md). The [overview](https://github.com/Leko1101/SpaceRace-Extreme/issues/89) shows what can start now.

import AppKit

/// About 150 SF Symbols for the Intent maker, each with the words a name might use ("Watch" → tv). The idea of a bundled,
/// searchable name list is from xnth97/SymbolPicker (MIT); the list is our own, and each name is checked with
/// `NSImage(systemSymbolName:)`, so a symbol this macOS lacks never shows.
enum SymbolCatalog {
    static let all: [(name: String, words: String)] = [
        ("tv", "watch video videos movie movies film films show shows talk talks youtube stream series"),
        ("play.rectangle", "video play youtube clip clips"), ("film", "film movie cinema"),
        ("book", "read reading books book novel"), ("book.closed", "book library novel"), ("books.vertical", "library books shelf reading"),
        ("newspaper", "news know headlines press"), ("doc.text", "doc document article paper write"), ("text.book.closed", "guide manual"),
        ("bookmark", "reference save bookmark keep"), ("flask", "try experiment test lab"), ("testtube.2", "test lab science"),
        ("hammer", "build make project fix tool"), ("wrench.and.screwdriver", "tools fix repair diy"), ("screwdriver", "fix diy"),
        ("lightbulb", "idea ideas think"), ("exclamationmark.circle", "problem problems issue annoyance"),
        ("exclamationmark.triangle", "warning risk"), ("questionmark.circle", "question ask why learn"),
        ("cart", "buy shop shopping store purchase"), ("bag", "shop shopping buy bag"), ("creditcard", "pay money buy bills"),
        ("dollarsign.circle", "money finance invest budget"), ("chart.line.uptrend.xyaxis", "stocks invest growth trend"),
        ("cup.and.saucer", "coffee cafe tea drink"), ("fork.knife", "food eat restaurant restaurants dinner lunch"),
        ("frying.pan", "cook cooking recipe recipes kitchen"), ("birthday.cake", "cake bake baking birthday"),
        ("wineglass", "wine drink bar"), ("carrot", "vegetable garden food healthy"),
        ("heart", "love like favorite health"), ("star", "favorite best star"), ("bolt", "fast energy quick power"),
        ("flame", "hot fire trending"), ("sparkles", "magic new ai clean"), ("wand.and.stars", "magic ai create"),
        ("brain", "learn think mind ai study"), ("brain.head.profile", "think mind psychology"),
        ("mic", "podcast podcasts audio record voice"), ("headphones", "listen podcast podcasts audio"),
        ("music.note", "music song songs listen album"), ("music.note.list", "playlist music songs"), ("guitars", "guitar music play"),
        ("pianokeys", "piano music practice"), ("gift", "gift gifts present presents birthday"), ("party.popper", "party celebrate event"),
        ("gamecontroller", "game games play gaming"), ("dice", "game board games random"), ("puzzlepiece", "puzzle game plugin"),
        ("airplane", "travel trip trips flight fly"), ("car", "car drive road trip"), ("bicycle", "bike ride cycling"),
        ("figure.run", "run running exercise fitness sport"), ("figure.walk", "walk walking hike"), ("dumbbell", "gym workout fitness"),
        ("sportscourt", "sport sports game"), ("tennis.racket", "tennis sport"), ("figure.yoga", "yoga stretch"),
        ("leaf", "nature plant plants green garden"), ("tree", "nature tree outdoors"), ("mountain.2", "hike mountain outdoors"),
        ("sun.max", "summer sun weather outdoors"), ("moon", "night sleep evening"), ("cloud", "weather cloud"),
        ("camera", "photo photos photography picture"), ("photo", "photo photos image images picture"),
        ("paintbrush", "art paint design draw"), ("paintpalette", "art colour color design"), ("pencil", "write draft edit"),
        ("scribble", "draw sketch"), ("ruler", "measure design"), ("scissors", "cut craft"),
        ("chevron.left.forwardslash.chevron.right", "code coding programming developer dev"), ("terminal", "terminal shell cli command"),
        ("cpu", "hardware computer chip"), ("server.rack", "server servers hosting infra"), ("network", "network web api"),
        ("globe", "web world internet sites language"), ("link", "link links url"), ("safari", "browser web explore"),
        ("app", "app apps software"), ("square.stack.3d.up", "stack layers tools"), ("cube", "3d model object"),
        ("shippingbox", "package delivery ship"), ("archivebox", "archive keep store"), ("tray", "inbox tray"),
        ("folder", "folder files project"), ("paperclip", "attachment file"), ("doc.on.clipboard", "clipboard copy notes"),
        ("note.text", "notes note memo"), ("list.bullet", "list lists todo"), ("checklist", "checklist todo tasks"),
        ("checkmark.circle", "done check finish"), ("calendar", "calendar event events date plan"), ("clock", "time later schedule"),
        ("alarm", "alarm wake reminder"), ("hourglass", "wait later time"), ("timer", "timer focus"),
        ("bell", "remind reminder notify"), ("flag", "flag goal goals mark"), ("target", "goal goals focus aim"),
        ("trophy", "win award goal"), ("medal", "award achievement"), ("rosette", "award badge"),
        ("person", "person people someone"), ("person.2", "people friends team"), ("person.3", "team group community"),
        ("figure.2.and.child.holdinghands", "family kids"), ("house", "home house"), ("building.2", "work office company"),
        ("briefcase", "work job jobs career"), ("graduationcap", "learn course courses school study"), ("studentdesk", "study school"),
        ("bubble.left", "chat talk message"), ("bubble.left.and.bubble.right", "chat discuss conversation"),
        ("envelope", "email mail letter"), ("phone", "call phone"), ("quote.bubble", "quote quotes say"),
        ("megaphone", "announce marketing"), ("speaker.wave.2", "sound audio"), ("waveform", "audio voice sound"),
        ("antenna.radiowaves.left.and.right", "radio broadcast"), ("wifi", "wifi internet"), ("lock", "security private secure"),
        ("key", "password key access"), ("shield", "safe security protect"), ("eye", "see watch look"),
        ("magnifyingglass", "search find research"), ("binoculars", "explore look scout"), ("map", "map maps place places"),
        ("mappin", "place places location visit"), ("location", "location nearby"), ("signpost.right", "direction way"),
        ("pawprint", "pet pets dog cat animal"), ("fish", "fish ocean"), ("bird", "bird nature"), ("ladybug", "bug bugs"),
        ("ant", "bug small"), ("tortoise", "slow later"), ("hare", "fast quick"),
        ("cross.case", "health medical doctor"), ("pills", "medicine health"), ("bed.double", "sleep rest"),
        ("drop", "water drink"), ("snowflake", "winter cold"), ("umbrella", "rain weather"),
        ("tshirt", "clothes fashion wear"), ("eyeglasses", "glasses read"), ("crown", "best top king"),
        ("flame.circle", "hot trending"), ("rocket", "launch startup ship"), ("paperplane", "send ship launch"),
        ("bolt.horizontal", "connect power"), ("puzzlepiece.extension", "extension plugin"), ("gearshape", "settings config setup"),
        ("slider.horizontal.3", "adjust tune settings"), ("sparkle", "ai new spark"), ("atom", "science physics"),
        ("function", "math maths formula"), ("sum", "math total"), ("percent", "discount deal sale"),
        ("tag", "tag label price"), ("ticket", "ticket tickets event concert"), ("theatermasks", "theater drama show"),
        ("popcorn", "movie cinema watch"), ("sofa", "home relax furniture"), ("lamp.desk", "desk work setup"),
        ("keyboard", "keyboard type"), ("desktopcomputer", "mac computer desktop"), ("laptopcomputer", "laptop mac computer"),
        ("iphone", "phone ios iphone mobile app"), ("applewatch", "watch wearable"), ("printer", "print printer"),
    ]

    /// Every catalogue symbol this macOS can draw, once.
    static let available: [(name: String, words: String)] = all.filter { NSImage(systemSymbolName: $0.name, accessibilityDescription: nil) != nil }

    /// Symbols whose name or words match the text, best first; all of them for empty text.
    static func search(_ text: String) -> [String] {
        let q = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return available.map(\.name) }
        let words = q.split(separator: " ").map(String.init)
        return available.filter { s in words.allSatisfy { s.name.contains($0) || s.words.contains($0) } }
            .sorted { a, b in
                let aw = a.words.split(separator: " ").contains { $0 == q }, bw = b.words.split(separator: " ").contains { $0 == q }
                return aw && !bw
            }.map(\.name)
    }

    /// The icon a typed name suggests ("Watch" → tv, "Recipes" → frying.pan): a whole word match first.
    static func suggest(for name: String) -> String? {
        let words = name.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        for w in words {
            if let hit = available.first(where: { $0.words.split(separator: " ").contains { $0 == w } }) { return hit.name }
        }
        for w in words where w.count >= 3 {
            if let hit = available.first(where: { $0.words.split(separator: " ").contains { $0.hasPrefix(w) } }) { return hit.name }
        }
        return nil
    }
}

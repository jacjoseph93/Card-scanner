import SwiftUI

/// A match: pick a place or agree to post, message each other, then confirm the swap.
struct DealView: View {
    let id: String
    let database: CardDatabase
    @Binding var path: [TradeRoute]
    @Environment(CardCollection.self) private var collection
    @Environment(TradeBook.self) private var book
    @State private var changing = false
    @State private var how = SwapPlan.How.meet
    @State private var place = ""
    @State private var when = Date.now.addingTimeInterval(86_400)
    @State private var text = ""
    @State private var confirming = false
    @State private var leaving = false

    var body: some View {
        TradePage(title: "Your swap") {
            if let deal = book.deals.first(where: { $0.id == id }) { content(deal) } else { Text("This swap has been called off.").foregroundStyle(Theme.soft).frame(maxWidth: .infinity) }
        }
        .onAppear { book.problem = nil }
    }

    @ViewBuilder private func content(_ deal: Deal) -> some View {
        let who = deal.other.name
        SwapPair(give: deal.give, get: deal.get, giveMine: true)
        if deal.isDone {
            VStack(alignment: .leading, spacing: 10) {
                Text("Swap complete").font(.title2.bold())
                Text(book.isPractice ? "That’s how a swap works. This one was practice, so your collection is unchanged." : "You both have your new cards. Your collection is up to date.").foregroundStyle(Theme.soft)
                Button("Clear this from my list") { path.removeAll(); book.clear(deal) }.buttonStyle(RaisedButton())
            }
            .tradePanel()
        } else {
            Text("You matched with \(who)").font(.title2.bold()).frame(maxWidth: .infinity)
            Problem()
            planning(deal)
            if let a = book.arranged(deal), a.plan.how == .post, a.agreed { PostingPanel(deal: deal) }
            messages(deal)
            finishing(deal)
            SafetyNote()
        }
        Color.clear.frame(height: 0).onAppear { book.look(at: deal) }.onChange(of: book.theirs(deal)) { book.look(at: deal) }
    }

    // MARK: Where and when

    @ViewBuilder private func planning(_ deal: Deal) -> some View {
        let arranged = book.arranged(deal), who = deal.other.name
        VStack(alignment: .leading, spacing: 12) {
            Text("Organise the swap").font(.title3.bold())
            if let a = arranged, !changing {
                Label { Text(a.plan.how == .post ? "Both send by tracked post" : a.plan.place).font(.headline) } icon: { Image(systemName: a.plan.how == .post ? "shippingbox.fill" : "mappin.and.ellipse").foregroundStyle(Theme.lilac) }
                if let when = a.plan.when { Label { Text(when.formatted(date: .complete, time: .shortened)) } icon: { Image(systemName: "calendar").foregroundStyle(Theme.lilac) } }
                Text(a.agreed ? "You’ve both agreed." : a.byMe ? "Waiting for \(who) to agree." : "\(who) suggested this.").font(.subheadline).foregroundStyle(Theme.soft)
                if !a.agreed && !a.byMe { Button { book.agree(deal) } label: { Text("That works for me").frame(maxWidth: .infinity) }.buttonStyle(ShineButton()) }
                HStack(spacing: 10) {
                    Button(a.byMe || a.agreed ? "Change it" : "Suggest something else") { how = a.plan.how; place = a.plan.place; if let w = a.plan.when, w > .now { when = w }; changing = true }.buttonStyle(RaisedButton())
                    if a.agreed, let url = maps(a.plan) { Link(destination: url) { Label("Open in Maps", systemImage: "map.fill") }.buttonStyle(RaisedButton()) }
                }
            } else {
                Switcher(items: [(SwapPlan.How.meet, "Meet up"), (.post, "Post it")], chosen: $how)
                if how == .meet {
                    TradeField("Somewhere busy and public", text: $place)
                    DatePicker("Day and time", selection: $when, in: Date.now...).frame(minHeight: 44)
                } else { Text("You both send your card with tracking. Once you’ve both agreed, you share addresses here and Jazka makes each of you a label to print.").font(.subheadline).foregroundStyle(Theme.soft) }
                HStack(spacing: 10) {
                    Button(how == .meet ? "Suggest this" : "Suggest posting") { if book.suggest(how, place: place, when: when, for: deal) { changing = false } }.buttonStyle(ShineButton())
                    if changing { Button("Cancel") { changing = false; book.problem = nil }.buttonStyle(RaisedButton()) }
                }
            }
        }
        .tradePanel()
    }

    private func maps(_ plan: SwapPlan) -> URL? {
        guard plan.how == .meet else { return nil }
        var c = URLComponents(string: "https://maps.apple.com/"); c?.queryItems = [URLQueryItem(name: "q", value: plan.place)]
        return c?.url
    }

    // MARK: Messages

    private func messages(_ deal: Deal) -> some View {
        let said = book.conversation(deal), who = deal.other.name
        return VStack(alignment: .leading, spacing: 12) {
            Text("Messages with \(who)").font(.title3.bold())
            ForEach(Array(said.enumerated()), id: \.offset) { _, line in bubble(line.message, mine: line.mine) }
            if said.contains(where: { !$0.mine && TradeRules.looksRisky($0.message.text) }) {
                Label("Careful: a swap never needs money, bank details or a code. If \(who) is asking for any of those, call it off.", systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0xFFCB2E))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(["Does this weekend suit?", "I’m running late", "I’m here", "Thanks!"], id: \.self) { quick in Button(quick) { _ = book.say(quick, in: deal) }.buttonStyle(RaisedButton()) } }
            }
            HStack(spacing: 10) {
                TradeField("Message", text: $text)
                Button { if book.say(text, in: deal) { text = "" } } label: { Image(systemName: "arrow.up").font(.headline).foregroundStyle(.white).frame(width: 48, height: 48).glossy(Theme.shine, radius: 24) }
                    .buttonStyle(.plain).accessibilityLabel("Send").disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .tradePanel()
    }

    private func bubble(_ m: TradeMessage, mine: Bool) -> some View {
        VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
            Group {
                if mine { Text(m.text).padding(.horizontal, 14).padding(.vertical, 9).glossy(Theme.shine, radius: 18) } else { Text(m.text).padding(.horizontal, 14).padding(.vertical, 9).glossy(Theme.raised, radius: 18) }
            }
            .foregroundStyle(.white)
            Text(m.sent.formatted(date: .omitted, time: .shortened)).font(.caption2).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading).padding(mine ? .leading : .trailing, 44).accessibilityElement(children: .combine)
    }

    // MARK: Done, or off

    private func finishing(_ deal: Deal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(deal.iHaveIt ? "You have your card" : "When you’ve swapped").font(.title3.bold())
            if deal.iHaveIt { Text("Waiting for \(deal.other.name) to say they have theirs.").foregroundStyle(Theme.soft) } else {
                Text(book.isPractice ? "Check the card first. Then tap below to finish. This is practice, so your collection won’t change." : "Check the card before you hand yours over. Then tap below and your collection updates by itself.").foregroundStyle(Theme.soft)
                Button { confirming = true } label: { Text("I have my new card").frame(maxWidth: .infinity) }.buttonStyle(ShineButton())
                Button("Call it off", role: .destructive) { leaving = true }.frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .tradePanel()
        .confirmationDialog("Do you have \(deal.get.title) in your hands?", isPresented: $confirming, titleVisibility: .visible) { Button("Yes, I have it") { finish(deal) } }
        .confirmationDialog("Call this swap off? Your messages are deleted.", isPresented: $leaving, titleVisibility: .visible) { Button("Call it off", role: .destructive) { path.removeAll(); book.callOff(deal) } }
    }

    private func finish(_ deal: Deal) {
        guard book.received(deal), !book.isPractice else { return }
        if collection.swap(give: deal.give, get: database.entry(for: deal.get)) { book.forget(deal.give.entryID) }
    }
}

// MARK: Posting it

/// Addresses, a label to print and tracking, once both people have agreed to post.
struct PostingPanel: View {
    let deal: Deal
    @Environment(TradeBook.self) private var book
    @State private var mine = PostalAddress()
    @State private var editing = false
    @State private var tracking = ""
    @State private var label: LabelFile?
    private struct LabelFile: Identifiable { let url: URL; var id: URL { url } }

    var body: some View {
        let me = book.mine(deal), them = book.theirs(deal), who = deal.other.name
        VStack(alignment: .leading, spacing: 12) {
            Text("1. Your postal address").font(.title3.bold())
            if let a = me.address, !editing {
                Text(a.lines.joined(separator: "\n"))
                Button("Change") { mine = a; editing = true }.buttonStyle(RaisedButton())
            } else {
                Text("Only \(who) sees this. A PO Box or Parcel Locker works too, and it’s deleted if the swap is called off or cleared.").font(.subheadline).foregroundStyle(Theme.soft)
                TradeField("Name", text: $mine.name).textContentType(.name)
                TradeField("Street or PO Box", text: $mine.street).textContentType(.streetAddressLine1)
                TradeField("Suburb", text: $mine.suburb).textContentType(.addressCity)
                HStack(spacing: 10) {
                    TradeField("State", text: $mine.state).textContentType(.addressState)
                    TradeField("Postcode", text: $mine.postcode).textContentType(.postalCode).keyboardType(.numbersAndPunctuation)
                }
                Button("Share with \(who)") { if book.share(mine, in: deal) { editing = false } }.buttonStyle(ShineButton())
            }
            Divider().overlay(Theme.line)
            Text("2. Your label").font(.title3.bold())
            if let to = them.address, let from = me.address {
                PostalLabel(to: to, from: from).frame(width: 600, height: 400).scaleEffect(0.5).frame(width: 300, height: 200).clipShape(.rect(cornerRadius: 8)).frame(maxWidth: .infinity)
                Button { label = PostalLabel.file(to: to, from: from).map(LabelFile.init) } label: { Label("Print or save label", systemImage: "printer.fill").frame(maxWidth: .infinity) }.buttonStyle(ShineButton())
                Text("This is the address only, so you still need to pay for postage. A prepaid tracked envelope from the post office covers both. Put the card in a sleeve and a hard case, and get a scan at the counter.").font(.subheadline).foregroundStyle(Theme.soft)
            } else { Text(them.address == nil ? "Your label appears here once \(who) has shared their address." : "\(who) has shared their address. Share yours and your label appears here.").foregroundStyle(Theme.soft) }
            Divider().overlay(Theme.line)
            Text("3. Tracking").font(.title3.bold())
            HStack(spacing: 10) {
                TradeField("Your tracking number", text: $tracking).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Save") { _ = book.setTracking(tracking, in: deal) }.buttonStyle(RaisedButton())
            }
            if let url = Self.track(me.tracking) { Link("Track the card you sent", destination: url).frame(minHeight: 44) }
            if book.isPractice, !them.tracking.isEmpty { Text("\(who)’s number is \(them.tracking). It’s pretend, so there’s nothing to track.").foregroundStyle(Theme.soft) }
            else if let url = Self.track(them.tracking) { Link("Track \(who)’s card (\(them.tracking))", destination: url).frame(minHeight: 44) }
            else { Text("\(who) hasn’t added a number yet.").foregroundStyle(Theme.soft) }
        }
        .tradePanel()
        .onAppear { tracking = me.tracking }
        .sheet(item: $label) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
    }

    static func track(_ number: String) -> URL? { number.isEmpty ? nil : URL(string: "https://auspost.com.au/mypost/track/#/details/\(number)") }
}

/// Drawn at 150 by 100 mm, the size of a common parcel label.
struct PostalLabel: View {
    let to: PostalAddress, from: PostalAddress

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("TO").font(.system(size: 16, weight: .bold))
            ForEach(Array(to.lines.enumerated()), id: \.offset) { _, line in Text(line).font(.system(size: 34, weight: .bold)).lineLimit(1).minimumScaleFactor(0.4) }
            Spacer(minLength: 0)
            Rectangle().frame(height: 2).padding(.vertical, 12)
            Text("FROM").font(.system(size: 14, weight: .bold))
            ForEach(Array(from.lines.enumerated()), id: \.offset) { _, line in Text(line).font(.system(size: 18)).lineLimit(1).minimumScaleFactor(0.4) }
            Text("TRADING CARD. PLEASE DO NOT BEND.").font(.system(size: 16, weight: .bold)).padding(.top, 14)
        }
        .foregroundStyle(.black).padding(28).frame(width: 600, height: 400, alignment: .topLeading).background(.white)
        .overlay { Rectangle().strokeBorder(.black, lineWidth: 2).padding(10) }
    }

    /// A picture at about 300 dots an inch, ready to print.
    @MainActor static func file(to: PostalAddress, from: PostalAddress) -> URL? {
        let renderer = ImageRenderer(content: PostalLabel(to: to, from: from)); renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { return nil }
        let url = URL.temporaryDirectory.appending(path: "jazka-label.png")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
}

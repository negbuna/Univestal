import SwiftUI
import PhotosUI

struct ProfileView: View {
    @EnvironmentObject private var session: SessionManager
    @State private var selection: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    PhotosPicker(selection: $selection, matching: .images) {
                        Group {
                            if let image {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.circle.fill").resizable().scaledToFit().foregroundStyle(.gray)
                            }
                        }
                        .frame(width: 200, height: 200)
                        .clipShape(Circle())
                    }
                    .accessibilityLabel("Change profile picture")
                    if let user = session.currentUser {
                        Text(user.username).font(.title.weight(.semibold))
                            .multilineTextAlignment(.center)
                        if let date = user.joinedAt {
                            Text("Member since \(date.formatted(.dateTime.month(.wide).year()))")
                        }
                    }
                    Divider()
                }
                .padding()
            }
            .task(id: selection) {
                guard let url = session.photoURL else { return }
                guard let selection else {
                    image = UIImage(contentsOfFile: url.path)
                    return
                }
                do {
                    guard let data = try await selection.loadTransferable(type: Data.self),
                          let original = UIImage(data: data),
                          let thumbnail = await original.byPreparingThumbnail(ofSize: CGSize(width: 600, height: 600)),
                          let jpeg = thumbnail.jpegData(compressionQuality: 0.85)
                    else { throw AuthError.storageError }
                    try Task.checkCancellation()
                    guard session.photoURL == url else { return }
                    try jpeg.write(to: url, options: [.atomic, .completeFileProtection])
                    image = thumbnail
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            }
            .alert("Couldn’t save this picture", isPresented: $failed) { Button("OK") {} }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(destination: SettingsView()) { Image(systemName: "gearshape.fill") }
                        .accessibilityLabel("Settings")
                }
            }
        }
    }
}

import type { Metadata } from "next";
import { Inter, Space_Grotesk } from "next/font/google";
import { ClerkProvider } from "@clerk/nextjs";
import { Providers } from "@/components/Providers";
import "./globals.css";

const inter = Inter({ subsets: ["latin"], variable: "--font-inter" });
const spaceGrotesk = Space_Grotesk({ subsets: ["latin"], variable: "--font-space-grotesk" });

export const metadata: Metadata = {
  title: { default: "RemoteAI Jobs", template: "%s | RemoteAI Jobs" },
  description: "AI-powered remote job matching. Find your perfect remote role in seconds.",
  keywords: ["remote jobs", "AI job matching", "work from home", "tech jobs", "remote work"],
  openGraph: {
    title: "RemoteAI Jobs",
    description: "AI-powered remote job matching platform",
    url: "https://remoteaijobs.com",
    siteName: "RemoteAI Jobs",
    type: "website",
  },
  twitter: { card: "summary_large_image", site: "@RemoteAIJobs" },
  robots: { index: true, follow: true },
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <ClerkProvider>
      <html lang="en" className="dark" suppressHydrationWarning>
        <body className={`${inter.variable} ${spaceGrotesk.variable} font-sans antialiased bg-zinc-950 text-zinc-100`}>
          <Providers>{children}</Providers>
        </body>
      </html>
    </ClerkProvider>
  );
}

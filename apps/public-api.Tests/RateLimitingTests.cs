using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace PublicApi.Tests;

public sealed class RateLimitingTests
{
    // Program は tools/database（Nexus.Database）と曖昧になるため、PublicApi アセンブリ内の型でホストを特定する。
    private sealed class PublicApiFactory : WebApplicationFactory<PublicApi.Controllers.LogsController>;

    [Fact(Timeout = 30000)]
    public async Task Logs_ExceedingLimit_Returns429WithRetryAfter()
    {
        await WithClientAsync(new() { ["RateLimiting:Policies:log-ingest:PermitLimit"] = "2" }, async client =>
        {
            for (var i = 0; i < 2; i++)
            {
                using var ok = await client.PostAsJsonAsync("/api/logs", new { });
                Assert.NotEqual(HttpStatusCode.TooManyRequests, ok.StatusCode);
            }

            using var limited = await client.PostAsJsonAsync("/api/logs", new { });
            Assert.Equal(HttpStatusCode.TooManyRequests, limited.StatusCode);
            Assert.True(limited.Headers.RetryAfter is not null);
        });
    }

    [Fact(Timeout = 30000)]
    public async Task LogsBatch_HasSeparateBudgetFromSingleLogs()
    {
        await WithClientAsync(new()
        {
            ["RateLimiting:Policies:log-ingest:PermitLimit"] = "1",
            ["RateLimiting:Policies:log-ingest-batch:PermitLimit"] = "1"
        }, async client =>
        {
            using var single = await client.PostAsJsonAsync("/api/logs", new { });
            using var batch = await client.PostAsJsonAsync("/api/logs/batch", new { });
            Assert.NotEqual(HttpStatusCode.TooManyRequests, single.StatusCode);
            Assert.NotEqual(HttpStatusCode.TooManyRequests, batch.StatusCode);

            using var batchLimited = await client.PostAsJsonAsync("/api/logs/batch", new { });
            Assert.Equal(HttpStatusCode.TooManyRequests, batchLimited.StatusCode);
        });
    }

    [Fact(Timeout = 30000)]
    public async Task Health_IsNeverRateLimited()
    {
        await WithClientAsync(new() { ["RateLimiting:Policies:log-ingest:PermitLimit"] = "1" }, async client =>
        {
            for (var i = 0; i < 20; i++)
            {
                using var response = await client.GetAsync("/health");
                Assert.Equal(HttpStatusCode.OK, response.StatusCode);
            }
        });
    }

    // admin-api-tests の Disabled_DoesNotLimit をログ送信で書き直したもの（E8-7 r1 §1.7 の4）。
    [Fact(Timeout = 30000)]
    public async Task Disabled_DoesNotLimit()
    {
        await WithClientAsync(new()
        {
            ["RateLimiting:Enabled"] = "false",
            ["RateLimiting:Policies:log-ingest:PermitLimit"] = "1"
        }, async client =>
        {
            for (var i = 0; i < 5; i++)
            {
                using var response = await client.PostAsJsonAsync("/api/logs", new { });
                Assert.NotEqual(HttpStatusCode.TooManyRequests, response.StatusCode);
            }
        });
    }

    // 本番の経路：Caddy の network を KnownNetworks に渡し、X-Forwarded-For の端末ごとに制限する（NexusInfra DEC-1）。
    [Theory(Timeout = 30000)]
    [InlineData("172.30.250.2", false)]
    [InlineData("172.30.250.18", true)]
    public async Task KnownNetworks_TrustsForwardedClientOnlyFromThatNetwork(string proxy, bool sharesOneBudget)
    {
        await WithClientAsync(new()
        {
            ["RateLimiting:KnownNetworks:0"] = "172.30.250.0/28",
            ["RateLimiting:Policies:log-ingest:PermitLimit"] = "1"
        }, async client =>
        {
            Assert.NotEqual(HttpStatusCode.TooManyRequests, await PostFromAsync(client, "203.0.113.1"));
            Assert.Equal(sharesOneBudget, await PostFromAsync(client, "203.0.113.2") == HttpStatusCode.TooManyRequests);
            Assert.Equal(HttpStatusCode.TooManyRequests, await PostFromAsync(client, "203.0.113.1"));
        }, IPAddress.Parse(proxy));
    }

    private static async Task<HttpStatusCode> PostFromAsync(HttpClient client, string forwardedFor)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/logs") { Content = JsonContent.Create(new { }) };
        request.Headers.Add("X-Forwarded-For", forwardedFor);
        using var response = await client.SendAsync(request);
        return response.StatusCode;
    }

    /// <summary>TestServer には接続元 IP が無いため、直前のプロキシの IP を先頭で入れる。</summary>
    private sealed class RemoteAddressFilter(IPAddress address) : IStartupFilter
    {
        public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> next) => app =>
        {
            app.Use((context, following) =>
            {
                context.Connection.RemoteIpAddress = address;
                return following(context);
            });
            next(app);
        };
    }

    private static async Task WithClientAsync(Dictionary<string, string?> overrides, Func<HttpClient, Task> test, IPAddress? remoteAddress = null)
    {
        var databasePath = Path.Combine(Path.GetTempPath(), $"nexus-public-ratelimit-{Guid.NewGuid():N}.db");
        try
        {
            using var factory = new PublicApiFactory().WithWebHostBuilder(builder =>
            {
                builder.UseEnvironment("Development");
                builder.ConfigureAppConfiguration((_, config) =>
                {
                    overrides["DatabaseProvider"] = "sqlite";
                    overrides["ConnectionStrings:AdminDatabase"] = $"Data Source={databasePath}";
                    config.AddInMemoryCollection(overrides);
                });
                if (remoteAddress is not null)
                    builder.ConfigureServices(services => services.AddSingleton<IStartupFilter>(new RemoteAddressFilter(remoteAddress)));
            });
            using var client = factory.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });
            await test(client);
        }
        finally
        {
            File.Delete(databasePath);
        }
    }
}

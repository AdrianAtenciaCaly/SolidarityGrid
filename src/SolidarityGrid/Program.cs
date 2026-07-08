using SolidarityGrid.Services;

namespace SolidarityGrid
{
    public class Program
    {
        public static void Main(string[] args)
        {
            var builder = WebApplication.CreateBuilder(args);

            // Add services to the container
            builder.Services.AddControllers();
            builder.Services.AddEndpointsApiExplorer();
            builder.Services.AddSwaggerGen();

            // HTTP Client factory for inter-node communication
            builder.Services.AddHttpClient();

            // Services
            builder.Services.AddSingleton<NodeRegistry>();
            builder.Services.AddScoped<PaymentProcessor>();
            builder.Services.AddHostedService<HeartbeatService>();

            // Health checks
            builder.Services.AddHealthChecks();

            // CORS
            builder.Services.AddCors(options =>
            {
                options.AddPolicy("AllowAll",
                    builder => builder.AllowAnyOrigin().AllowAnyMethod().AllowAnyHeader());
            });

            var app = builder.Build();

            // Configure the HTTP request pipeline
            if (app.Environment.IsDevelopment())
            {
                app.UseSwagger();
                app.UseSwaggerUI();
            }

            app.UseCors("AllowAll");
            app.UseAuthorization();
            app.MapControllers();
            app.MapHealthChecks("/health");

            // Get node info
            var nodeId = Environment.GetEnvironmentVariable("NODE_ID") ??
                         $"node-{Guid.NewGuid():N}".Substring(0, 8);
            var port = Environment.GetEnvironmentVariable("PORT") ?? "8080";

            app.Logger.LogInformation($"🚀 Starting SolidarityGrid node: {nodeId} on port {port}");

            app.Run($"http://*:{port}");
        }
    }
}
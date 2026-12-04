# Use the official AWS Lambda Python 3.11 runtime image
FROM public.ecr.aws/lambda/python:3.11

# Install system compiler and development tools
RUN yum install -y gcc gcc-c++ make && yum clean all

# Copy requirements file into the container
COPY lambdas/gold/vehicle_pings/requirements.txt ${LAMBDA_TASK_ROOT}/

# Install pinned dependencies specified in requirements.txt
RUN pip install --no-cache-dir -r ${LAMBDA_TASK_ROOT}/requirements.txt

# Copy the Lambda function handler and dbt project into the task root
COPY lambdas/gold/vehicle_pings/handler.py ${LAMBDA_TASK_ROOT}/
COPY dbt_project/ ${LAMBDA_TASK_ROOT}/dbt_project/

# Set environment variables for dbt and AWS region
ENV DBT_PROJECT_DIR=${LAMBDA_TASK_ROOT}/dbt_project
ENV DBT_PROFILES_DIR=${LAMBDA_TASK_ROOT}/dbt_project
ENV DBT_TARGET=prod
ENV AWS_DEFAULT_REGION=us-east-2

# Set the CMD to handler function
CMD [ "handler.lambda_handler" ]
# Use the official AWS Lambda Python 3.11 runtime image
FROM public.ecr.aws/lambda/python:3.11

# Install system compiler tools required for building packages from source
RUN dnf install -y gcc gcc-c++ make && yum clean all

# Copy requirements file into the container
COPY requirements.txt ${LAMBDA_TASK_ROOT}

# Install dependencies specified in requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# Copy the Lambda function handler and data processing scripts into the task root
COPY lambda_function.py ${LAMBDA_TASK_ROOT}
COPY ingest.py ${LAMBDA_TASK_ROOT}

# Set the CMD to handler function
CMD [ "lambda_function.lambda_handler" ]
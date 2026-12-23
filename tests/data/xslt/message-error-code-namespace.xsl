<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:message with an error code in the namespace of the W3C codes -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="err">
  <xsl:template match="/">
    <out><xsl:message terminate="yes" error-code="err:FOAR0001">m</xsl:message></out>
  </xsl:template>
</xsl:stylesheet>

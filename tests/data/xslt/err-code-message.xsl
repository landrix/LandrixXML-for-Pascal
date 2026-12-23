<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:message with an error code of its own -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:my="urn:my">
  <xsl:template name="main">
    <out><xsl:message terminate="yes" error-code="my:E-1">m</xsl:message></out>
  </xsl:template>
</xsl:stylesheet>

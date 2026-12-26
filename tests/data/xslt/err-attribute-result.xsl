<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- an attribute alone as the principal result cannot be serialized -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:template match="/">
    <xsl:variable name="a" as="element()"><Amount currencyID="EUR"/></xsl:variable>
    <xsl:sequence select="$a/@currencyID"/>
  </xsl:template>
</xsl:stylesheet>

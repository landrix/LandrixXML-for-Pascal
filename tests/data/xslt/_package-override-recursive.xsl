<xsl:package name="urn:landrix:test:override-recursive" package-version="1.0" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="#all">
<xsl:function name="f:fac" as="xs:integer" visibility="public">
  <xsl:param name="n" as="xs:integer"/>
  <xsl:sequence select="if ($n le 1) then 1 else $n * f:fac($n - 1)"/>
</xsl:function>
</xsl:package>

<xsl:package name="urn:accumulator-library" package-version="1.0" version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:p="urn:acc-package" exclude-result-prefixes="#all">
<!-- an accumulator belongs to its package -->
<xsl:accumulator name="count" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="own" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + 10"/>
</xsl:accumulator>
<xsl:function name="p:count" visibility="public">
  <xsl:param name="node" as="node()"/>
  <xsl:sequence select="$node/accumulator-after('count'), $node/accumulator-after('own')"/>
</xsl:function>
</xsl:package>

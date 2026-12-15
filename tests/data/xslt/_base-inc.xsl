<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f">
<!-- module of json-to-xml-include-base.xsl -->
<xsl:variable name="f:plain" select="parse-xml#1"/>
<xsl:variable name="f:items" xml:base="http://inc/"
  select="parse-xml#1, json-to-xml(?), function($s) { parse-xml-fragment($s) }"/>
<xsl:function name="f:mk" xml:base="http://inc/fn/">
  <xsl:sequence select="json-to-xml#1"/>
</xsl:function>
</xsl:stylesheet>

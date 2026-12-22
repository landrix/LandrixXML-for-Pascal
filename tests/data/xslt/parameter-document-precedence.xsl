<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an attribute of xsl:result-document takes precedence over its output
     definition, also over that definition's parameter document (XSLT
     3.0 25.1): indent="no" wins over the document's indent; Saxon lets the
     document win (Saxon difference: parameter-document-precedence) -->
<xsl:output name="f" parameter-document="_parameter-document.xml"/>
<xsl:template match="/">
  <xsl:result-document format="f" indent="no"><a><b>c</b></a></xsl:result-document>
</xsl:template>
</xsl:stylesheet>

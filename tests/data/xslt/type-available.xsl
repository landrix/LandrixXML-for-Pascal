<?xml version="1.0" encoding="UTF-8"?>
<!-- type-available() (XSLT 3.0 24.1.4): the built-in types of XML Schema
     and xs:numeric; a lexical QName (no prefix: no namespace) or an
     EQName; a string that is no name and has no colon is not
     available -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:q="http://www.w3.org/2001/XMLSchema"
    exclude-result-prefixes="xs q">
  <xsl:template match="/">
    <out>
      <xsl:for-each select="'xs:anyType', 'xs:anySimpleType', 'xs:anyAtomicType', 'xs:untyped',
          'xs:untypedAtomic', 'xs:string', 'xs:int', 'xs:short', 'xs:NCName', 'xs:ID', 'xs:NOTATION',
          'xs:ENTITIES', 'xs:NMTOKENS', 'xs:IDREFS', 'xs:dayTimeDuration', 'xs:numeric', ' q:integer ',
          'Q{http://www.w3.org/2001/XMLSchema}date', 'Q{http://www.w3.org/2001/XMLSchema}heh', 'Q{}int', 'int',
          'xs:unknownType', 'xsl:unknownType', '1x', ''">
        <t name="{.}" v="{type-available(.)}"/>
      </xsl:for-each>
      <f v="{function-available('type-available')} {function-available('type-available', 1)}"/>
      <u><xsl:if test="true()" use-when="type-available('xs:int')">static</xsl:if></u>
    </out>
  </xsl:template>
</xsl:stylesheet>
